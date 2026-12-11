import Cocoa
import ScreenSaver
import WebKit
import SwiftUI
import CoreImage
import ObjectiveC.runtime

/// Native macOS screen saver shell around the Johnny Web engine. The engine is
/// the same battle-tested JavaScript runtime that runs in the browser port; this
/// class gives it a real screen saver life cycle, a native settings sheet and a
/// few carefully chosen modern touches.
@objc(JohnnySaverView)
final class JohnnySaverView: ScreenSaverView, WKNavigationDelegate, WKScriptMessageHandler {

    private let prefs = JohnnyPrefs()
    private var server: LocalWebServer?
    private var webView: WKWebView?
    private var overlayView: JohnnyOverlayView?
    private var splashView: JohnnySplashView?
    private var configWindow: NSWindow?
    private var readyTimer: Timer?
    private var bootDate: Date?
    private var didReveal = false
    private var retryCount = 0
    private var activityToken: NSObjectProtocol?
    private var watchdogTimer: Timer?
    private var hiddenChecks = 0
    private var previewOptionsButton: NSButton?
    private var previewImageView: NSImageView?
    private lazy var staticPreviewImage: NSImage? = {
        guard let url = Bundle(for: JohnnySaverView.self).url(forResource: "preview", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }()
    private var backdropView: NSView?
    private var snapshotTimer: Timer?
    private var sideBars: [NSView] = []
    private var lifecycleObservers: [NSObjectProtocol] = []
    private var becameActive = false

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        autoresizesSubviews = true
        installPreviewOptionsButton()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        autoresizesSubviews = true
        installPreviewOptionsButton()
    }

    private func previewButtonRect() -> NSRect {
        let width = min(120, max(76, bounds.width * 0.5))
        return NSRect(x: (bounds.width - width) / 2, y: 8, width: width, height: 22)
    }

    private func layoutPreviewButton() {
        guard isPreview, let button = previewOptionsButton else { return }
        button.frame = previewButtonRect()
    }

    private func drawPreviewButton() {
        // Drawn into the snapshot too: the System Settings preview card is a
        // non-interactive snapshot, so the subview alone is not enough.
        let b = previewButtonRect()
        let path = NSBezierPath(roundedRect: b, xRadius: 6, yRadius: 6)
        NSColor(white: 0.16, alpha: 0.94).setFill()
        path.fill()
        NSColor(white: 0.24, alpha: 1).setStroke()
        path.lineWidth = 1
        path.stroke()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor(white: 0.94, alpha: 1)
        ]
        let title = "Optionen…" as NSString
        let size = title.size(withAttributes: attrs)
        title.draw(at: NSPoint(x: b.midX - size.width / 2, y: b.midY - size.height / 2), withAttributes: attrs)
    }

    private func installPreviewOptionsButton() {
        guard isPreview, previewOptionsButton == nil else { return }
        let button = NSButton(title: "Optionen…", target: self, action: #selector(openPreviewOptions))
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.font = .systemFont(ofSize: 11, weight: .medium)
        button.frame = previewButtonRect()
        button.autoresizingMask = [.minXMargin, .maxXMargin, .maxYMargin]
        addSubview(button, positioned: .above, relativeTo: nil)
        previewOptionsButton = button
    }

    deinit {
        readyTimer?.invalidate()
        server?.stop()
    }

    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        if isPreview, let image = staticPreviewImage, image.size.width > 0, image.size.height > 0 {
            let scale = max(bounds.width / image.size.width, bounds.height / image.size.height)
            let w = image.size.width * scale
            let h = image.size.height * scale
            let rect = NSRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
            drawPreviewButton()
            return
        }
        // The webview is transparent outside the 4:3 stage, so this gradient is
        // what shows on the side bars. Time-aware so it reads as the night sky
        // at night and the day sky during the day, with the horizon at ~31%.
        let night = isNightHour()
        let sky = night
            ? NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.18, alpha: 1)
            : NSColor(calibratedRed: 0.0, green: 0.90, blue: 0.91, alpha: 1)
        let sea = night
            ? NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.08, alpha: 1)
            : NSColor(calibratedRed: 0.02, green: 0.05, blue: 0.52, alpha: 1)
        let mid = sky.blended(withFraction: 0.5, of: sea) ?? sea
        if let gradient = NSGradient(colors: [sky, mid, sea]) {
            gradient.draw(in: dirtyRect, angle: 90)
        }
    }

    // MARK: - Screen saver life cycle

    override func startAnimation() {
        super.startAnimation()
        layoutPreviewButton()
        guard webView == nil else { return }
        boot()
    }

    override func stopAnimation() {
        super.stopAnimation()
        guard !isPreview else { return }
        exit(0)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        // Catch the dismissal before the view is detached: the page (and its
        // AudioContext) must be silenced while it is still reachable.
        if newWindow == nil, !isPreview {
            exit(0)
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layoutPreviewButton()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        layoutPreviewButton()
        // Some macOS versions fail to call stopAnimation when the saver is
        // dismissed. Once the view leaves its window, release the machinery.
        if window == nil, !isPreview {
            exit(0)
        }
    }

    // MARK: - Boot

    private func boot() {
        didReveal = false
        bootDate = Date()
        if isPreview {
            showStaticPreview()
            return
        }
        registerLifecycleObservers()

        guard let webRoot = Bundle(for: JohnnySaverView.self).url(forResource: "web", withExtension: nil) else {
            showBootFailure("Die Web-Ressourcen fehlen im Saver-Bundle.")
            return
        }

        let server: LocalWebServer
        do {
            server = LocalWebServer(root: webRoot)
            let port = try server.start()
            self.server = server
            setupWebView(port: port)
        } catch {
            showBootFailure("Der lokale Webserver konnte nicht starten: \(error)")
            return
        }
    }

    private func setupWebView(port: UInt16) {
        let configuration = WKWebViewConfiguration()
        // A screen-saver window lives under the lock screen and is reported as
        // occluded/hidden. These switches keep WebKit driving the page.
        Self.setPrivateBool(configuration.preferences, "_setPageVisibilityBasedProcessSuppressionEnabled:", false)
        Self.setPrivateBool(configuration.preferences, "_setHiddenPageDOMTimerThrottlingEnabled:", false)
        Self.setPrivateBool(configuration.preferences, "_setHiddenPageDOMTimerThrottlingAutoIncreases:", false)
        Self.setPrivateBool(configuration.preferences, "_setRequiresUserGestureForAudioPlayback:", false)
        configuration.websiteDataStore = .default()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.suppressesIncrementalRendering = false

        let controller = configuration.userContentController
        controller.add(self, name: "johnnyPrefs")
        controller.add(self, name: "johnnyLog")

        let compact = isPreview || bounds.width < 400 || bounds.height < 300
        let seed = prefs.webSeed(preview: compact)
        if let data = try? JSONSerialization.data(withJSONObject: seed, options: [.sortedKeys]),
           let json = String(data: data, encoding: .utf8) {
            controller.addUserScript(
                WKUserScript(
                    source: Self.storageShimScript(seedJSON: Self.jsSafeJSON(json), preview: compact),
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: true
                )
            )
        }
        controller.addUserScript(
            WKUserScript(
                source: """
                (function () {
                    var forced = \(ProcessInfo.processInfo.environment["JOHNNY_STAGE_WIDTH"] ?? "");
                    if (forced) { window.__JC_STAGE_WIDTH = Number(forced); return; }
                    window.__JC_STAGE_WIDTH = 640;
                })();
                """,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        )
        controller.addUserScript(
            WKUserScript(
                source: Self.styleScript(ambient: prefs.ambient),
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        )

        let webView = WKWebView(frame: bounds, configuration: configuration)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = self
        if #available(macOS 12.0, *) {
            webView.underPageBackgroundColor = .clear
        }
        webView.setValue(false, forKey: "drawsBackground")
        webView.allowsMagnification = false
        webView.allowsBackForwardNavigationGestures = false
        Self.setPrivateBool(webView, "_setWindowOcclusionDetectionEnabled:", false)
        self.webView = webView
        if compact {
            Self.setPageMuted(webView, true)
        }
        addSubview(webView)

        let overlay = JohnnyOverlayView(frame: bounds)
        overlay.autoresizingMask = [.width, .height]
        overlay.showClock = prefs.clock
        overlay.showVignette = prefs.vignette
        overlay.previewMode = isPreview
        addSubview(overlay)
        self.overlayView = overlay

        installPreviewOptionsButton()

        if activityToken == nil {
            activityToken = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleDisplaySleepDisabled],
                reason: "Johnny Castaway screen saver"
            )
        }

        guard let url = URL(string: "http://127.0.0.1:\(port)/?saver") else {
            showBootFailure("Ungültige lokale Adresse.")
            return
        }
        if ProcessInfo.processInfo.environment["JOHNNY_DEBUG"] == "1" {
            FileHandle.standardError.write(Data("Johnny: loading \(url.absoluteString)\n".utf8))
        }
        webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))

        // Safety net for the clock; the web view itself is always visible now.
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, !self.didReveal else { return }
            self.reveal()
        }

        // The legacy host does not always call stopAnimation. If our window is
        // gone, silence the page and tear it down ourselves.
        watchdogTimer?.invalidate()
        let watchdog = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.watchdogTick()
        }
        RunLoop.main.add(watchdog, forMode: .common)
        watchdogTimer = watchdog
    }

    @objc private func openPreviewOptions() {
        NSLog("JohnnyCastaway: options clicked")
        // Present the options in-process. Launching the separate options app
        // from this sandboxed saver triggered a macOS TCC prompt ("allow the
        // saver to open the settings"), so we no longer do that.
        guard let sheet = configureSheet else { return }
        if let parent = window?.sheetParent ?? window {
            parent.beginSheet(sheet, completionHandler: nil)
        } else {
            sheet.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func registerLifecycleObservers() {
        guard lifecycleObservers.isEmpty else { return }
        let distributed = DistributedNotificationCenter.default()
        lifecycleObservers.append(distributed.addObserver(forName: NSNotification.Name("com.apple.screensaver.didstop"), object: nil, queue: .main) { [weak self] _ in
            guard let self, !self.isPreview else { return }
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            task.arguments = ["legacyScreenSaver"]
            try? task.run()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { exit(0) }
        })
        let center = NotificationCenter.default
        lifecycleObservers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.becameActive = true
        })
        lifecycleObservers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, !self.isPreview, self.becameActive else { return }
            self.teardownWeb(exitHost: true)
        })
        lifecycleObservers.append(center.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.teardownWeb(exitHost: true)
        })
        lifecycleObservers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, !self.isPreview else { return }
            self.teardownWeb(exitHost: true)
        })
        lifecycleObservers.append(center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, !self.isPreview, let window = note.object as? NSWindow else { return }
            if !window.occlusionState.contains(.visible) {
                self.teardownWeb(exitHost: true)
            }
        })
    }

    private func watchdogTick() {
        guard !isPreview else { return }
        guard webView != nil, let bootDate, Date().timeIntervalSince(bootDate) > 4 else { return }
        let inactive = !isPreview && becameActive && !NSApp.isActive
        let gone = inactive || window == nil || window?.isVisible == false || isHiddenOrHasHiddenAncestor
        if gone {
            hiddenChecks += 1
            if hiddenChecks >= 2 {
                silenceAudio()
                teardownWeb()
            }
        } else {
            hiddenChecks = 0
        }
    }

    private func silenceAudio() {
        webView?.evaluateJavaScript("window.__jcSilence && window.__jcSilence()", completionHandler: nil)
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        startReadyPolling()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleNavigationFailure(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleNavigationFailure(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // WebKit occasionally kills its content process under memory pressure.
        guard !isPreview else { return }
        revealSplashFailure("Der Bildprozess wurde beendet. Neuer Versuch …")
        restartWeb()
    }

    private func handleNavigationFailure(_ error: Error) {
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled { return }
        if retryCount < 1 {
            retryCount += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.restartWeb()
            }
            return
        }
        revealSplashFailure("Johnny konnte die Seite nicht laden (\(nsError.localizedDescription)).")
    }

    // MARK: - Readiness

    private func startReadyPolling() {
        readyTimer?.invalidate()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.pollReadiness()
        }
        RunLoop.main.add(timer, forMode: .common)
        readyTimer = timer
        pollReadiness()
    }

    private func pollReadiness() {
        guard let webView, !didReveal else { return }
        if let bootDate, Date().timeIntervalSince(bootDate) > 20 {
            reveal()
            return
        }
        let script = """
        (function () {
            var body = document.body;
            if (!body) return 'booting';
            var error = document.getElementById('data-error');
            if (error && error.classList.contains('visible')) return 'error';
            if (body.classList.contains('jc-full-view') && !document.getElementById('jc-loading')) return 'ready';
            return 'booting';
        })();
        """
        webView.evaluateJavaScript(script) { [weak self] result, _ in
            guard let self, !self.didReveal else { return }
            if let state = result as? String {
                if state == "ready" {
                    self.reveal()
                } else if state == "error" {
                    self.splashView?.showFailure("Die Spieldaten fehlen oder sind beschädigt. Bitte den Bildschirmschoner neu bauen.")
                }
            }
        }
    }

    private func reveal() {
        guard !didReveal else { return }
        didReveal = true
        readyTimer?.invalidate()
        readyTimer = nil
        if let splash = splashView {
            splash.dismiss()
            splashView = nil
        }
        overlayView?.beginClock(after: isPreview ? 0 : 5)
    }

    private func revealSplashFailure(_ message: String) {
        readyTimer?.invalidate()
        readyTimer = nil
        splashView?.showFailure(message)
    }

    private func showBootFailure(_ message: String) {
        readyTimer?.invalidate()
        readyTimer = nil
        if let splash = splashView {
            splash.showFailure(message)
        } else {
            let field = NSTextField(labelWithString: message)
            field.textColor = .white
            field.font = .systemFont(ofSize: 13)
            field.alignment = .center
            field.frame = bounds.insetBy(dx: 40, dy: 40)
            field.autoresizingMask = [.width, .height]
            addSubview(field)
        }
    }

    // MARK: - Teardown / restart

    private func installSideBars() {
        guard !isPreview, sideBars.isEmpty else { return }
        let night = isNightHour()
        let sky: NSColor = night
            ? NSColor(calibratedRed: 0.03, green: 0.06, blue: 0.20, alpha: 1)
            : NSColor(calibratedRed: 0.0, green: 0.72, blue: 0.85, alpha: 1)
        let sea: NSColor = night
            ? NSColor(calibratedRed: 0.01, green: 0.01, blue: 0.06, alpha: 1)
            : NSColor(calibratedRed: 0.03, green: 0.25, blue: 0.60, alpha: 1)
        let mid = sky.blended(withFraction: 0.5, of: sea) ?? sea
        for _ in 0..<2 {
            let side = NSView(frame: .zero)
            side.wantsLayer = true
            let gradient = CAGradientLayer()
            gradient.colors = [sky.cgColor, mid.cgColor, sea.cgColor]
            gradient.locations = [0, 0.31, 1]
            gradient.startPoint = CGPoint(x: 0.5, y: 0)
            gradient.endPoint = CGPoint(x: 0.5, y: 1)
            side.layer = gradient
            addSubview(side, positioned: .above, relativeTo: webView)
            sideBars.append(side)
        }
        updateSideBars()
    }

    private func isNightHour() -> Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour < 6 || hour >= 18
    }

    private func updateSideBars() {
        guard !isPreview, sideBars.count == 2 else { return }
        let stageH = bounds.height
        let stageW = stageH * 4.0 / 3.0
        let sideW = max(0, (bounds.width - stageW) / 2)
        let left = NSRect(x: 0, y: 0, width: sideW, height: stageH)
        let right = NSRect(x: bounds.width - sideW, y: 0, width: sideW, height: stageH)
        sideBars[0].frame = left
        sideBars[1].frame = right
        (sideBars[0].layer as? CAGradientLayer)?.frame = left
        (sideBars[1].layer as? CAGradientLayer)?.frame = right
    }

    override func layout() {
        super.layout()
        layoutPreviewButton()
    }

    private func showStaticPreview() {
        needsDisplay = true
    }

    private func installSideGradientSampler() {
        guard !isPreview else { return }
        snapshotTimer?.invalidate()
        snapshotTimer = Timer(timeInterval: 6.0, repeats: true) { [weak self] _ in
            self?.refreshSideGradient()
        }
        if let snapshotTimer { RunLoop.main.add(snapshotTimer, forMode: .common) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refreshSideGradient()
        }
    }

    private func refreshSideGradient() {
        guard !isPreview, sideBars.count == 2, let webView else { return }
        webView.takeSnapshot(with: nil) { [weak self] image, _ in
            guard let self, let image, self.sideBars.count == 2 else { return }
            guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
            let sw = 64
            let sh = max(16, Int((Double(sw) * Double(cg.height) / Double(cg.width)).rounded()))
            var px = [UInt8](repeating: 0, count: sw * sh * 4)
            guard let ctx = CGContext(data: &px, width: sw, height: sh, bitsPerComponent: 8,
                                      bytesPerRow: sw * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: CGFloat(sw), height: CGFloat(sh)))
            // Raw CGContext is bottom-left origin: y=0 is the sea, y=sh-1 is the sky.
            let gameW = max(1, Int((Double(sh) * 4.0 / 3.0).rounded()))
            let gx = max(0, min(sw - 1, (sw - gameW) / 2 + 2))
            func avg(_ yRange: Range<Int>) -> (CGFloat, CGFloat, CGFloat) {
                var r = 0.0, g = 0.0, b = 0.0, n = 0.0
                for y in yRange {
                    let i = (y * sw + gx) * 4
                    if Int(px[i + 3]) < 40 { continue }
                    r += Double(px[i]); g += Double(px[i + 1]); b += Double(px[i + 2]); n += 1
                }
                if n == 0 { return (0, 0, 0) }
                return (CGFloat(r / n / 255.0), CGFloat(g / n / 255.0), CGFloat(b / n / 255.0))
            }
            let sky = avg(0..<max(1, sh / 10))
            let sea = avg((sh - max(1, sh / 5))..<sh)
            self.applySideGradient(skyL: sky, seaL: sea, skyR: sky, seaR: sea)
        }
    }

    private func applySideGradient(skyL: (CGFloat, CGFloat, CGFloat), seaL: (CGFloat, CGFloat, CGFloat),
                                   skyR: (CGFloat, CGFloat, CGFloat), seaR: (CGFloat, CGFloat, CGFloat)) {
        func color(_ t: (CGFloat, CGFloat, CGFloat), _ a: CGFloat = 1) -> CGColor {
            NSColor(calibratedRed: t.0, green: t.1, blue: t.2, alpha: a).cgColor
        }
        func mix(_ a: (CGFloat, CGFloat, CGFloat), _ b: (CGFloat, CGFloat, CGFloat)) -> CGColor {
            NSColor(calibratedRed: (a.0 + b.0) / 2, green: (a.1 + b.1) / 2, blue: (a.2 + b.2) / 2, alpha: 1).cgColor
        }
        func set(_ layer: CAGradientLayer?, sky: (CGFloat, CGFloat, CGFloat), sea: (CGFloat, CGFloat, CGFloat)) {
            layer?.colors = [color(sky), mix(sky, sea), color(sea)]
            layer?.locations = [0, 0.31, 1]
        }
        set(sideBars[0].layer as? CAGradientLayer, sky: skyL, sea: seaL)
        set(sideBars[1].layer as? CAGradientLayer, sky: skyR, sea: seaR)
    }

    private func teardownWeb(exitHost: Bool = false) {
        if !lifecycleObservers.isEmpty {
            let center = NotificationCenter.default
            lifecycleObservers.forEach { center.removeObserver($0) }
            lifecycleObservers.removeAll()
        }
        let oldWebView = webView
        let oldServer = server
        webView = nil
        server = nil
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        hiddenChecks = 0
        readyTimer?.invalidate()
        readyTimer = nil
        overlayView?.stopClock()
        overlayView?.removeFromSuperview()
        overlayView = nil
        splashView?.removeFromSuperview()
        splashView = nil
        snapshotTimer?.invalidate()
        snapshotTimer = nil
        sideBars.forEach { $0.removeFromSuperview() }
        sideBars.removeAll()
        backdropView?.removeFromSuperview()
        backdropView = nil
        if !isPreview {
            previewOptionsButton?.removeFromSuperview()
            previewOptionsButton = nil
        }
        previewImageView?.removeFromSuperview()
        previewImageView = nil
        bootDate = nil
        didReveal = false
        if let activityToken {
            ProcessInfo.processInfo.endActivity(activityToken)
            self.activityToken = nil
        }

        guard let oldWebView else {
            oldServer?.stop()
            if exitHost && !isPreview { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { exit(0) } }
            return
        }

        // 1. Mute immediately at the WebKit layer.
        Self.setPageMuted(oldWebView, true)
        if #available(macOS 12.0, *) {
            oldWebView.setAllMediaPlaybackSuspended(true, completionHandler: nil)
            oldWebView.pauseAllMediaPlayback(completionHandler: nil)
        }
        // 2. Close every tracked AudioContext and pause media elements while
        //    the page is still alive, then release the web view.
        oldWebView.evaluateJavaScript(
            "window.__jcSilence && window.__jcSilence(); " +
            "try { document.querySelectorAll('audio,video').forEach(function (m) { m.pause(); m.muted = true; m.volume = 0; }); } catch (e) {} 0"
        ) { _, _ in
            // Navigating the still-living web view to a blank document is the
            // final safety net: it tears down every media element and Web Audio
            // context in the page even if the app re-created one.
            oldWebView.loadHTMLString("<html><body style=\"background:#000\"></body></html>", baseURL: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                oldWebView.stopLoading()
                oldWebView.navigationDelegate = nil
                oldWebView.configuration.userContentController.removeAllScriptMessageHandlers()
                oldWebView.removeFromSuperview()
                oldServer?.stop()
                if exitHost && !self.isPreview {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) }
                }
            }
        }
    }

    private func restartWeb() {
        guard !isPreview else { return }
        teardownWeb()
        boot()
    }

    // MARK: - Storage bridge

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "johnnyLog" {
            if ProcessInfo.processInfo.environment["JOHNNY_DEBUG"] == "1" {
                FileHandle.standardError.write(Data("JS: \(message.body)\n".utf8))
            }
            return
        }
        guard message.name == "johnnyPrefs",
              let body = message.body as? [String: Any],
              let op = body["op"] as? String
        else { return }
        prefs.applyStorage(op: op, key: body["key"] as? String, value: body["value"] as? String)
    }

    // MARK: - Settings sheet

    override var hasConfigureSheet: Bool { true }

    override var configureSheet: NSWindow? {
        if let configWindow { return configWindow }
        prefs.reload()

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 574),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.title = "Johnny Castaway"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(
            rootView: JohnnyConfigView(
                prefs: prefs,
                onCancel: { [weak self] in self?.dismissConfig(save: false) },
                onSave: { [weak self] in self?.dismissConfig(save: true) }
            )
        )
        if let contentView = window.contentView {
            contentView.frame = NSRect(x: 0, y: 0, width: 560, height: 574)
        }
        window.center()
        configWindow = window
        return window
    }

    private func dismissConfig(save: Bool) {
        if save {
            prefs.save()
        } else {
            prefs.reload()
        }
        if let window = configWindow {
            if let parent = window.sheetParent {
                parent.endSheet(window)
            } else {
                NSApp.endSheet(window)
            }
            window.orderOut(nil)
            configWindow = nil
        }
        if save, webView != nil {
            restartWeb()
        }
    }

    // MARK: - Debug helpers (used by the local test host)

    @objc func debugSnapshot(_ path: String) {
        guard let webView else { return }
        webView.takeSnapshot(with: nil) { [weak self] image, _ in
            guard let self, let image else { return }
            let size = self.bounds.size
            let composite = NSImage(size: size)
            composite.lockFocus()
            NSColor.black.setFill()
            NSRect(origin: .zero, size: size).fill()
            image.draw(in: NSRect(origin: .zero, size: size))
            if let overlay = self.overlayView {
                overlay.draw(overlay.bounds)
                for subview in overlay.subviews {
                    subview.draw(subview.bounds)
                }
            }
            composite.unlockFocus()
            guard let tiff = composite.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:])
            else { return }
            try? png.write(to: URL(fileURLWithPath: path))

            if let webTiff = image.tiffRepresentation,
               let webRep = NSBitmapImageRep(data: webTiff),
               let webPNG = webRep.representation(using: .png, properties: [:]) {
                try? webPNG.write(to: URL(fileURLWithPath: path + "-web.png"))
            }
        }
    }

    @objc func debugConfigWindow() -> NSWindow? {
        configureSheet
    }

    @objc func debugSplashSnapshot(_ path: String) {
        let view = JohnnySplashView(frame: NSRect(x: 0, y: 0, width: 1280, height: 800))
        view.alphaValue = 1
        let image = NSImage(size: view.bounds.size)
        image.lockFocus()
        view.draw(view.bounds)
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:])
        else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    @objc func debugIsReady() -> Bool {
        didReveal
    }

    @objc func debugAudioTest() {
        webView?.evaluateJavaScript("""
        (function () {
            var C = window.AudioContext || window.webkitAudioContext;
            if (!C) { try { window.webkit.messageHandlers.johnnyLog.postMessage('audio: no API'); } catch (e) {} return; }
            var context = new C();
            var before = context.state;
            context.resume().then(function () {
                try { window.webkit.messageHandlers.johnnyLog.postMessage('audio: ' + before + ' -> ' + context.state); } catch (e) {}
            }).catch(function (error) {
                try { window.webkit.messageHandlers.johnnyLog.postMessage('audio: ' + before + ' error ' + error); } catch (e) {}
            });
        })();
        """)
    }

    @objc func debugDumpState() {
        guard let webView else {
            FileHandle.standardError.write(Data("Johnny: no web view\n".utf8))
            return
        }
        let script = """
        JSON.stringify({url: location.href, title: document.title, ready: document.readyState,
            body: document.body ? document.body.className : null,
            loading: !!document.getElementById('jc-loading'),
            error: document.getElementById('data-error') ? document.getElementById('data-error').className : null,
            text: document.body ? document.body.innerText.slice(0, 180) : null});
        """
        webView.evaluateJavaScript(script) { result, error in
            FileHandle.standardError.write(Data("STATE: \(String(describing: result)) \(String(describing: error))\n".utf8))
        }
        webView.evaluateJavaScript("typeof localStorage + ' | ' + (function(){ try { return localStorage.getItem('jc-story-day'); } catch (e) { return 'ERR ' + e.message; } })()") { result, error in
            FileHandle.standardError.write(Data("LS: \(String(describing: result)) \(String(describing: error))\n".utf8))
        }
        webView.evaluateJavaScript("JSON.stringify({bg: getComputedStyle(document.body).backgroundImage.slice(0,140), color: getComputedStyle(document.body).backgroundColor, style: !!document.querySelector('style[data-johnny-saver]'), clock: document.body.className})") { result, error in
            FileHandle.standardError.write(Data("CSS: \(String(describing: result)) \(String(describing: error))\n".utf8))
        }
        webView.evaluateJavaScript("JSON.stringify(window.__jcWorldDebug || null)") { result, error in
            FileHandle.standardError.write(Data("WORLD: \(String(describing: result)) \(String(describing: error))\n".utf8))
        }
    }

    private static func setPageMuted(_ webView: WKWebView, _ muted: Bool) {
        let selector = NSSelectorFromString("_setPageMuted:")
        guard let method = class_getInstanceMethod(WKWebView.self, selector) else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, UInt) -> Void
        let implementation = method_getImplementation(method)
        unsafeBitCast(implementation, to: Setter.self)(webView, selector, muted ? 1 : 0)
    }

    private static func setPrivateBool(_ object: NSObject, _ selectorName: String, _ value: Bool) {
        let selector = NSSelectorFromString(selectorName)
        guard let method = class_getInstanceMethod(type(of: object), selector) else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
        let implementation = method_getImplementation(method)
        unsafeBitCast(implementation, to: Setter.self)(object, selector, value)
    }

    // MARK: - Injected web code

    private static func jsSafeJSON(_ json: String) -> String {
        json
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
            .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }

    private static func storageShimScript(seedJSON: String, preview: Bool) -> String {
        """
        (function () {
            'use strict';
            try {
                try {
                    Object.defineProperty(document, 'hidden', { configurable: true, get: function () { return false; } });
                    Object.defineProperty(document, 'visibilityState', { configurable: true, get: function () { return 'visible'; } });
                } catch (error) {}

                var jcPreview = \(preview ? "true" : "false");
                var jcAudioContexts = [];
                var RealAudioContext = window.AudioContext || window.webkitAudioContext;
                if (RealAudioContext) {
                    var WrappedAudioContext = function () {
                        var context = new RealAudioContext();
                        jcAudioContexts.push(context);
                        if (jcPreview) {
                            try { context.suspend(); } catch (error) {}
                            context.resume = function () { return Promise.resolve(); };
                        }
                        return context;
                    };
                    WrappedAudioContext.prototype = RealAudioContext.prototype;
                    try { window.AudioContext = WrappedAudioContext; } catch (error) {}
                    try { window.webkitAudioContext = WrappedAudioContext; } catch (error) {}
                }
                window.__jcAudioContexts = jcAudioContexts;
                window.__jcSilence = function () {
                    for (var i = 0; i < jcAudioContexts.length; i++) {
                        try { jcAudioContexts[i].close(); }
                        catch (error) { try { jcAudioContexts[i].suspend(); } catch (ignored) {} }
                    }
                    jcAudioContexts.length = 0;
                    try {
                        var media = document.querySelectorAll('audio,video');
                        for (var j = 0; j < media.length; j++) { media[j].pause(); media[j].muted = true; }
                    } catch (error) {}
                };

                var seed = \(seedJSON) || {};
                var mem = new Map();
                Object.keys(seed).forEach(function (key) { mem.set(String(key), String(seed[key])); });
                var handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.johnnyPrefs;
                function notify(op, key, value) {
                    try {
                        if (handler) handler.postMessage({ op: op, key: key, value: value });
                    } catch (error) {}
                }
                var api = {
                    getItem: function (key) { key = String(key); return mem.has(key) ? mem.get(key) : null; },
                    setItem: function (key, value) { key = String(key); value = String(value); mem.set(key, value); notify('set', key, value); },
                    removeItem: function (key) { key = String(key); mem.delete(key); notify('remove', key); },
                    clear: function () { mem.clear(); notify('clear'); },
                    key: function (index) { index = Number(index) || 0; var keys = Array.from(mem.keys()); return keys[index] !== undefined ? keys[index] : null; }
                };
                Object.defineProperty(api, 'length', { get: function () { return mem.size; } });

                var installed = false;
                try {
                    window.addEventListener('error', function (event) {
                        try { window.webkit.messageHandlers.johnnyLog.postMessage(String(event.message) + ' @ ' + String(event.filename) + ':' + String(event.lineno)); } catch (error) {}
                    });
                    window.addEventListener('unhandledrejection', function (event) {
                        try { window.webkit.messageHandlers.johnnyLog.postMessage('unhandled: ' + String(event.reason)); } catch (error) {}
                    });
                    Object.defineProperty(window, 'localStorage', { configurable: true, get: function () { return api; } });
                    installed = window.localStorage === api;
                } catch (error) {}
                if (!installed) {
                    var proto = Storage.prototype;
                    proto.getItem = function (key) { return api.getItem(key); };
                    proto.setItem = function (key, value) { return api.setItem(key, value); };
                    proto.removeItem = function (key) { return api.removeItem(key); };
                    proto.clear = function () { return api.clear(); };
                    proto.key = function (index) { return api.key(index); };
                    Object.defineProperty(proto, 'length', { configurable: true, get: function () { return api.length; } });
                }
            } catch (error) {}
        })();
        """
    }

    private static func coverScript() -> String {
        """
        (function () {
            if (window.__jcCover) return;
            window.__jcCover = true;
            function apply() {
                var root = document.getElementById('root');
                if (!root) return;
                var k = Math.min(window.innerWidth / 640, window.innerHeight / 480) * 1.12;
                root.style.setProperty('transform', 'translate(-50%, -50%) scale(' + k + ')', 'important');
                root.style.setProperty('transform-origin', 'center', 'important');
                root.style.setProperty('left', '50%', 'important');
                root.style.setProperty('top', '50%', 'important');
                root.style.setProperty('margin-left', '0', 'important');
                root.style.setProperty('margin-top', '0', 'important');
            }
            apply();
            setInterval(apply, 500);
            window.addEventListener('resize', apply);
        })();
        """
    }

    private static func styleScript(ambient: Bool) -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        let night = hour < 6 || hour >= 18
        let sky = night ? "rgb(20,22,34)" : "rgb(0,235,236)"
        let sea = night ? "rgb(8,9,18)" : "rgb(6,10,130)"
        let bodyGradient = "linear-gradient(180deg, \(sky) 0%, \(sky) 31%, \(sea) 31.5%, \(sea) 100%)"

        return """
        (function () {
            try {
                var style = document.createElement('style');
                style.setAttribute('data-johnny-saver', '1');
                style.textContent = `
                    html, body { background: transparent !important; background-color: transparent !important; }
                    body.jc-saver { background: \(bodyGradient) !important; }
                    body.jc-saver #root.background { background: transparent !important; }
                    body.jc-saver #root { filter: blur(2.0px) saturate(1.06) contrast(0.96); }
                    body.jc-saver #root canvas { image-rendering: auto !important; filter: blur(1.4px); }
                    body.jc-saver #johnny-crt-output { image-rendering: auto !important; filter: blur(1.4px) saturate(1.05); }
                    body.jc-saver #settings-cog,
                    body.jc-saver #scene-flow-cog,
                    body.jc-saver #jc-deck-restore-bar,
                    body.jc-saver #enhanced-hud,
                    body.jc-saver #jc-tv-osd,
                    body.jc-saver #jc-pause-overlay { display: none !important; }
                `;
                (document.head || document.documentElement).appendChild(style);
            } catch (error) {}
        })();
        """
    }
}
