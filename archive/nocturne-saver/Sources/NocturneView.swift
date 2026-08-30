import ScreenSaver
import AppKit

/// Nocturne — an aurora-and-starfield clock screen saver.
///
/// A note on the defensive machinery below: since Sonoma, Apple's
/// `legacyScreenSaver` host has not reliably called `stopAnimation()`, and it
/// creates a fresh view on every wake without releasing the previous one. Left
/// alone that means N copies animating at once, forever. The `willstop`
/// observer, the lame-duck neutering and the idle `exit(0)` are all there to
/// work around that host, not to do anything clever.
@objc(NocturneView)
final class NocturneView: ScreenSaverView {

    private static let newInstanceNotification = Notification.Name("com.siddhesh.Nocturne.NewInstance")

    private let prefs = Prefs()
    private var aurora: Aurora
    private var stars: Starfield
    private var clockScale: Double = 1.0

    private var timer: Timer?
    private var startedAt: Date = Date()
    private var lastTick: Date = Date()
    private var elapsed: Double = 0

    /// Set when a newer instance takes over. A lame duck stops drawing and
    /// unhooks itself, but does not tear down the process — the new instance
    /// is living in it.
    private var lameDuck = false
    private var exitWorkItem: DispatchWorkItem?

    private lazy var timeFormatter = DateFormatter()
    private lazy var dateFormatter = DateFormatter()

    override init?(frame: NSRect, isPreview: Bool) {
        let p = Prefs()
        aurora = Aurora(palette: p.palette)
        // The System Settings thumbnail is tiny; a full field just reads as noise.
        let baseCount = isPreview ? 60 : 420
        stars = Starfield(palette: p.palette, count: Int(Double(baseCount) * p.starDensity))
        super.init(frame: frame, isPreview: isPreview)
        setup()
    }

    required init?(coder: NSCoder) {
        let p = Prefs()
        aurora = Aurora(palette: p.palette)
        stars = Starfield(palette: p.palette, count: Int(420 * p.starDensity))
        super.init(coder: coder)
        setup()
    }

    deinit {
        timer?.invalidate()
        DistributedNotificationCenter.default.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }

    private func setup() {
        wantsLayer = true
        animationTimeInterval = 1.0 / 30.0
        clockScale = prefs.clockScale
        refreshFormatters()

        // The host stops calling stopAnimation() on exit; this notification is
        // what actually fires. Undocumented, but it is what everyone uses.
        DistributedNotificationCenter.default.addObserver(
            self, selector: #selector(screenSaverWillStop(_:)),
            name: Notification.Name("com.apple.screensaver.willstop"), object: nil)

        // Announce ourselves, then listen — so every instance alive before this
        // one hears it and steps aside, and we hear the next one arrive.
        NotificationCenter.default.post(name: NocturneView.newInstanceNotification, object: self)
        NotificationCenter.default.addObserver(
            self, selector: #selector(newerInstanceArrived(_:)),
            name: NocturneView.newInstanceNotification, object: nil)
    }

    private func refreshFormatters() {
        let secs = prefs.showSeconds
        if prefs.use24Hour {
            timeFormatter.dateFormat = secs ? "HH:mm:ss" : "HH:mm"
        } else {
            timeFormatter.dateFormat = secs ? "h:mm:ss" : "h:mm"
        }
        dateFormatter.dateFormat = "EEEE, d MMMM"
    }

    // MARK: - Host lifecycle workarounds

    @objc private func newerInstanceArrived(_ note: Notification) {
        guard let sender = note.object as? NocturneView, sender !== self else { return }
        lameDuck = true
        timer?.invalidate()
        timer = nil
        removeFromSuperview()
    }

    @objc private func screenSaverWillStop(_ note: Notification) {
        stopAnimation()
    }

    // MARK: - Animation

    override func startAnimation() {
        guard !lameDuck else { return }
        super.startAnimation()

        exitWorkItem?.cancel()
        exitWorkItem = nil

        // Settings can change while we are parked in memory between showings.
        clockScale = prefs.clockScale
        refreshFormatters()

        startedAt = Date()
        lastTick = startedAt
        timer?.invalidate()
        // Our own timer rather than animateOneFrame(), which the host drives
        // unreliably. .common keeps it running during menu/settings tracking.
        let t = Timer(timeInterval: animationTimeInterval, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    override func stopAnimation() {
        super.stopAnimation()
        timer?.invalidate()
        timer = nil
        guard !lameDuck else { return }

        // Nothing releases this process, so it would otherwise sit resident
        // until logout. Give it a grace period in case the saver restarts.
        exitWorkItem?.cancel()
        let work = DispatchWorkItem { exit(0) }
        exitWorkItem = work
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + 65, execute: work)
    }

    private func tick() {
        guard !lameDuck else { return }
        let now = Date()
        let dt = min(now.timeIntervalSince(lastTick), 0.25)   // clamp across sleep
        lastTick = now
        elapsed += dt
        stars.advance(by: dt)
        needsDisplay = true
    }

    // MARK: - Drawing

    override func draw(_ rect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let size = bounds.size
        let palette = prefs.palette

        guard !lameDuck else {
            ctx.setFillColor(palette.base.cgColor)
            ctx.fill(bounds)
            return
        }

        aurora.draw(in: ctx, size: size, time: elapsed)
        stars.draw(in: ctx, size: size, time: elapsed)
        drawVignette(in: ctx, size: size)
        drawClock(size: size, palette: palette)
    }

    private func drawClock(size: CGSize, palette: Palette) {
        let ink = palette.ink
        let now = Date()

        // Everything scales off view height so the tiny System Settings preview
        // is a faithful miniature of the full screen, not a different layout.
        let timeSize = size.height * 0.155 * clockScale
        let dateSize = size.height * 0.026 * clockScale
        let msgSize  = size.height * 0.020 * clockScale

        let timeFont = NSFont.monospacedDigitSystemFont(ofSize: timeSize, weight: .ultraLight)
        let timeAttrs: [NSAttributedString.Key: Any] = [
            .font: timeFont,
            .foregroundColor: ink,
            .kern: -timeSize * 0.02,
        ]
        let timeText = timeFormatter.string(from: now) as NSString
        let timeDim = timeText.size(withAttributes: timeAttrs)

        // Optical centre sits a little above true centre; type centred by the
        // numbers looks low on a big display.
        let blockCentreY = size.height * 0.53
        let timeOrigin = CGPoint(x: (size.width - timeDim.width) / 2,
                                 y: blockCentreY - timeDim.height / 2)

        withShadow(blur: timeSize * 0.10, alpha: 0.35) {
            timeText.draw(at: timeOrigin, withAttributes: timeAttrs)
        }

        if prefs.showDate {
            let dateAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: dateSize, weight: .light),
                .foregroundColor: ink.withAlphaComponent(0.72),
                .kern: dateSize * 0.34,          // tracked out to sit under the numerals
            ]
            let dateText = dateFormatter.string(from: now).uppercased() as NSString
            let d = dateText.size(withAttributes: dateAttrs)
            withShadow(blur: dateSize * 0.6, alpha: 0.4) {
                dateText.draw(at: CGPoint(x: (size.width - d.width) / 2,
                                          y: timeOrigin.y - d.height - size.height * 0.030),
                              withAttributes: dateAttrs)
            }
        }

        let message = prefs.message.trimmingCharacters(in: .whitespacesAndNewlines)
        if !message.isEmpty {
            let msgAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: msgSize, weight: .regular),
                .foregroundColor: ink.withAlphaComponent(0.55),
                .kern: msgSize * 0.42,
            ]
            let msgText = message.uppercased() as NSString
            let m = msgText.size(withAttributes: msgAttrs)
            withShadow(blur: msgSize * 0.6, alpha: 0.4) {
                msgText.draw(at: CGPoint(x: (size.width - m.width) / 2,
                                         y: timeOrigin.y + timeDim.height + size.height * 0.022),
                             withAttributes: msgAttrs)
            }
        }
    }

    /// Type over a moving gradient needs a shadow or it disappears when a bright
    /// blob drifts underneath it.
    private func withShadow(blur: CGFloat, alpha: CGFloat, _ body: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = blur
        shadow.shadowOffset = .zero
        shadow.shadowColor = NSColor.black.withAlphaComponent(alpha)
        shadow.set()
        body()
        NSGraphicsContext.restoreGraphicsState()
    }

    // MARK: - Settings

    override var hasConfigureSheet: Bool { true }

    private var sheetController: ConfigSheetController?

    override var configureSheet: NSWindow? {
        let controller = sheetController ?? ConfigSheetController(prefs: prefs) { [weak self] in
            self?.settingsChanged()
        }
        sheetController = controller
        return controller.window
    }

    private func settingsChanged() {
        aurora = Aurora(palette: prefs.palette)
        let baseCount = isPreview ? 60 : 420
        stars = Starfield(palette: prefs.palette,
                          count: Int(Double(baseCount) * prefs.starDensity))
        clockScale = prefs.clockScale
        refreshFormatters()
        needsDisplay = true
    }
}
