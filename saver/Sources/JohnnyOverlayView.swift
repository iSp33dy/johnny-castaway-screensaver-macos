import Cocoa

/// Sits above the web view and adds the small modern touches: a soft cinematic
/// vignette and an optional clock. Everything is drawn with AppKit so it stays
/// crisp on Retina displays and costs almost nothing.
final class JohnnyOverlayView: NSView {

    private let clockView = JohnnyClockView()

    var showClock: Bool = true {
        didSet { clockView.isHidden = !showClock }
    }
    var showVignette: Bool = true {
        didSet { needsDisplay = true }
    }
    var previewMode: Bool = false {
        didSet { clockView.previewMode = previewMode }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        autoresizesSubviews = true

        clockView.frame = bounds
        clockView.autoresizingMask = [.width, .height]
        clockView.alphaValue = 0
        addSubview(clockView)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard showVignette, !previewMode, let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()

        // A very restrained vignette: the artwork stays untouched in the centre,
        // the outer third falls gently towards black.
        let colors = [
            NSColor.black.withAlphaComponent(0.0).cgColor,
            NSColor.black.withAlphaComponent(0.0).cgColor,
            NSColor.black.withAlphaComponent(0.10).cgColor,
            NSColor.black.withAlphaComponent(0.34).cgColor,
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.46, 0.78, 1.0]
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locations) {
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            let radius = hypot(bounds.width, bounds.height) * 0.55
            context.drawRadialGradient(
                gradient,
                startCenter: center,
                startRadius: 0,
                endCenter: center,
                endRadius: radius,
                options: [.drawsAfterEndLocation]
            )
        }
        context.restoreGState()
    }

    func beginClock(after delay: TimeInterval) {
        guard showClock, !previewMode else { return }
        clockView.start(after: delay)
    }

    func stopClock() {
        clockView.stop()
    }
}

final class JohnnyClockView: NSView {

    private var systemLocale: Locale {
        if let preferred = Locale.preferredLanguages.first {
            return Locale(identifier: preferred)
        }
        return Locale.current
    }

    var previewMode = false

    private var timer: Timer?
    private var started = false

    override var isOpaque: Bool { false }

    func start(after delay: TimeInterval) {
        guard !started, !previewMode else { return }
        started = true
        alphaValue = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.started else { return }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 1.6
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.animator().alphaValue = 1
            }
            self.scheduleTimer()
        }
    }

    func stop() {
        started = false
        timer?.invalidate()
        timer = nil
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let now = Date()
        let nextMinute = Calendar.current.nextDate(
            after: now,
            matching: DateComponents(second: 0),
            matchingPolicy: .nextTime
        ) ?? now.addingTimeInterval(30)
        let delay = max(1, nextMinute.timeIntervalSince(now))
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.needsDisplay = true
            self?.scheduleTimer()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !previewMode else { return }
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()

        let now = Date()
        let locale = systemLocale
        let dateFormatter = DateFormatter()
        dateFormatter.locale = locale
        dateFormatter.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        let dateText = dateFormatter.string(from: now).uppercased(with: locale)

        let timeFormatter = DateFormatter()
        timeFormatter.locale = locale
        if let template = DateFormatter.dateFormat(fromTemplate: "jmm", options: 0, locale: locale) {
            timeFormatter.dateFormat = template
        } else {
            timeFormatter.dateFormat = "HH:mm"
        }
        let timeText = timeFormatter.string(from: now)

        let margin: CGFloat = 44
        let dateFont = NSFont.systemFont(ofSize: 11, weight: .medium)
        let timeFont = NSFont.monospacedDigitSystemFont(ofSize: 32, weight: .light)

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.55)
        shadow.shadowBlurRadius = 12
        shadow.shadowOffset = NSSize(width: 0, height: -2)

        let dateStyle = NSMutableParagraphStyle()
        dateStyle.alignment = .right
        let dateAttributes: [NSAttributedString.Key: Any] = [
            .font: dateFont,
            .foregroundColor: NSColor.white.withAlphaComponent(0.46),
            .kern: 1.8,
            .paragraphStyle: dateStyle,
            .shadow: shadow,
        ]
        let timeStyle = NSMutableParagraphStyle()
        timeStyle.alignment = .right
        let timeAttributes: [NSAttributedString.Key: Any] = [
            .font: timeFont,
            .foregroundColor: NSColor.white.withAlphaComponent(0.80),
            .paragraphStyle: timeStyle,
            .shadow: shadow,
        ]

        let dateHeight: CGFloat = 14
        let timeHeight: CGFloat = 38
        let gap: CGFloat = 3
        let width = max(0, bounds.width - margin * 2)

        let timeRect = NSRect(x: margin, y: margin, width: width, height: timeHeight)
        let dateRect = NSRect(x: margin, y: margin + timeHeight + gap, width: width, height: dateHeight)
        (timeText as NSString).draw(in: timeRect, withAttributes: timeAttributes)
        (dateText as NSString).draw(in: dateRect, withAttributes: dateAttributes)

        context.restoreGState()
    }
}
