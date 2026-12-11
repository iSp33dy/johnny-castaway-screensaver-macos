import Cocoa

/// A quiet native boot card. The web engine needs a moment to wake up; instead
/// of showing its teal loading bar we show a black card with the wordmark, then
/// dissolve into the island.
final class JohnnySplashView: NSView {

    private let title = "Johnny Castaway"
    private let subtitle = "INSEL-BILDSCHIRMSCHONER"
    private var failure: String?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        autoresizingMask = [.width, .height]
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.55
            self.animator().alphaValue = 1
        }
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        dirtyRect.fill()

        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()

        // A barely visible teal pool of light keeps the black from feeling dead.
        let glowColors = [
            NSColor(calibratedRed: 0.10, green: 0.33, blue: 0.34, alpha: 0.22).cgColor,
            NSColor.clear.cgColor,
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0, 1]) {
            let center = CGPoint(x: bounds.midX, y: bounds.midY + bounds.height * 0.02)
            context.drawRadialGradient(
                gradient,
                startCenter: center,
                startRadius: 0,
                endCenter: center,
                endRadius: min(bounds.width, bounds.height) * 0.55,
                options: []
            )
        }

        let centerX = bounds.midX
        let centerY = bounds.midY

        if let failure {
            drawFailure(failure, centerX: centerX, centerY: centerY)
        } else {
            drawWordmark(centerX: centerX, centerY: centerY)
        }

        drawFooter(centerX: centerX)
        context.restoreGState()
    }

    private func drawWordmark(centerX: CGFloat, centerY: CGFloat) {
        let serif = NSFont.systemFont(ofSize: 40, weight: .semibold).fontDescriptor.withDesign(.serif)
        let titleFont = serif.flatMap { NSFont(descriptor: $0, size: 40) }
            ?? NSFont.systemFont(ofSize: 40, weight: .semibold)

        let titleStyle = NSMutableParagraphStyle()
        titleStyle.alignment = .center
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: NSColor(calibratedRed: 0.93, green: 0.86, blue: 0.72, alpha: 0.94),
            .kern: 0.4,
            .paragraphStyle: titleStyle,
        ]

        let subtitleStyle = NSMutableParagraphStyle()
        subtitleStyle.alignment = .center
        let subtitleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.36),
            .kern: 3.6,
            .paragraphStyle: subtitleStyle,
        ]

        let titleRect = NSRect(x: 0, y: centerY + 6, width: bounds.width, height: 52)
        let subtitleRect = NSRect(x: 0, y: centerY - 26, width: bounds.width, height: 16)
        (title as NSString).draw(in: titleRect, withAttributes: titleAttributes)
        (subtitle as NSString).draw(in: subtitleRect, withAttributes: subtitleAttributes)

        NSColor(calibratedRed: 0.93, green: 0.86, blue: 0.72, alpha: 0.22).setFill()
        NSRect(x: centerX - 28, y: centerY - 8, width: 56, height: 1).fill()
    }

    private func drawFailure(_ message: String, centerX: CGFloat, centerY: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 17, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.80),
            .paragraphStyle: style,
        ]
        let bodyAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.42),
            .paragraphStyle: style,
        ]
        ("Johnny ist nicht aufgetaucht." as NSString).draw(
            in: NSRect(x: 0, y: centerY + 12, width: bounds.width, height: 24),
            withAttributes: titleAttributes
        )
        (message as NSString).draw(
            in: NSRect(x: 40, y: centerY - 28, width: bounds.width - 80, height: 36),
            withAttributes: bodyAttributes
        )
    }

    private func drawFooter(centerX: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 8, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.20),
            .kern: 1.8,
            .paragraphStyle: style,
        ]
        ("1992 · DYNAMIX / SIERRA  —  NATIVE MACOS EDITION" as NSString).draw(
            in: NSRect(x: 0, y: 30, width: bounds.width, height: 12),
            withAttributes: attributes
        )
    }

    func showFailure(_ message: String) {
        failure = message
        needsDisplay = true
    }

    func dismiss() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.85
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            self.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            self?.removeFromSuperview()
        }
    }
}
