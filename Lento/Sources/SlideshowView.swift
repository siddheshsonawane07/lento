import AppKit
import QuartzCore

/// One fullscreen photo surface. Two layers crossfade into each other; the
/// incoming one optionally drifts (a slow Ken Burns push) for the whole time
/// it is on screen, so a long interval never looks like a frozen JPEG.
final class SlideshowView: NSView {

    private let layerA = CALayer()
    private let layerB = CALayer()
    private var showingA = true
    private let clockLabel = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor

        for l in [layerA, layerB] {
            l.frame = bounds
            l.contentsGravity = .resizeAspect   // never crop or distort the photo
            l.opacity = 0
            l.backgroundColor = NSColor.black.cgColor
            layer?.addSublayer(l)
        }

        clockLabel.font = .monospacedDigitSystemFont(ofSize: 44, weight: .thin)
        clockLabel.textColor = NSColor.white.withAlphaComponent(0.85)
        clockLabel.translatesAutoresizingMaskIntoConstraints = false
        clockLabel.shadow = {
            let s = NSShadow()
            s.shadowBlurRadius = 12
            s.shadowColor = .black
            s.shadowOffset = .zero
            return s
        }()
        addSubview(clockLabel)
        NSLayoutConstraint.activate([
            clockLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -46),
            clockLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -38),
        ])
        clockLabel.isHidden = !Prefs.showClock
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        // No implicit animation on resize, or a display change slides the photo.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layerA.frame = bounds
        layerB.frame = bounds
        CATransaction.commit()
    }

    func tickClock() {
        guard Prefs.showClock else { return }
        let f = DateFormatter()
        f.dateFormat = "h:mm"
        clockLabel.stringValue = f.string(from: Date())
    }

    /// Crossfades to `image`. `hold` is how long it will be up, which is also
    /// how long the drift runs so the motion never stops mid-photo.
    func present(_ image: CGImage, hold: Double) {
        let incoming = showingA ? layerB : layerA
        let outgoing = showingA ? layerA : layerB
        showingA.toggle()

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        incoming.contents = image
        incoming.frame = bounds
        incoming.transform = CATransform3DIdentity
        incoming.opacity = 0
        CATransaction.commit()

        let fade = max(0.1, Prefs.fadeSeconds)

        let fadeIn = CABasicAnimation(keyPath: "opacity")
        fadeIn.fromValue = 0
        fadeIn.toValue = 1
        fadeIn.duration = fade
        fadeIn.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        fadeIn.fillMode = .forwards
        fadeIn.isRemovedOnCompletion = false
        incoming.opacity = 1
        incoming.add(fadeIn, forKey: "fade")

        let fadeOut = CABasicAnimation(keyPath: "opacity")
        fadeOut.fromValue = 1
        fadeOut.toValue = 0
        fadeOut.duration = fade
        fadeOut.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        fadeOut.fillMode = .forwards
        fadeOut.isRemovedOnCompletion = false
        outgoing.opacity = 0
        outgoing.add(fadeOut, forKey: "fade")

        guard Prefs.kenBurns else { return }

        // Alternate the zoom direction and nudge sideways, so consecutive
        // photos don't all push the same way.
        let zoomIn = Bool.random()
        let from = zoomIn ? 1.0 : 1.10
        let to   = zoomIn ? 1.10 : 1.0
        let dx = Double.random(in: -0.018...0.018) * Double(bounds.width)
        let dy = Double.random(in: -0.012...0.012) * Double(bounds.height)

        let drift = CABasicAnimation(keyPath: "transform")
        drift.fromValue = CATransform3DScale(CATransform3DIdentity, from, from, 1)
        drift.toValue = CATransform3DConcat(
            CATransform3DScale(CATransform3DIdentity, to, to, 1),
            CATransform3DMakeTranslation(dx, dy, 0))
        drift.duration = hold + fade
        drift.timingFunction = CAMediaTimingFunction(name: .linear)
        drift.fillMode = .forwards
        drift.isRemovedOnCompletion = false
        incoming.add(drift, forKey: "drift")
    }
}
