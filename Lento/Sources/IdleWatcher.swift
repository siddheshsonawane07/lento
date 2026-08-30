import AppKit
import CoreGraphics

/// Starts the slideshow after the machine has been idle long enough.
///
/// Polls `CGEventSource` rather than hooking anything: it needs no accessibility
/// permission and costs nothing at a 5s cadence.
final class IdleWatcher {

    static let shared = IdleWatcher()
    private var timer: Timer?

    /// Any HID input at all — kCGAnyInputEventType.
    private var systemIdleSeconds: Double {
        guard let any = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
    }

    func start() {
        stop()
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard Prefs.autoStart, !SlideshowController.shared.isRunning else { return }
            // Don't relaunch straight back into a slideshow the user just left.
            guard Date().timeIntervalSince(SlideshowController.shared.lastStoppedAt) > 10 else { return }
            if self.systemIdleSeconds >= Prefs.idleMinutes * 60 {
                SlideshowController.shared.start()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }
}
