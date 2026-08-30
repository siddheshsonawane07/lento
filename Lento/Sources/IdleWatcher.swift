import AppKit
import CoreGraphics

/// Starts the slideshow after the machine has been idle long enough.
///
/// Polls `CGEventSource` rather than hooking anything: it needs no accessibility
/// permission and costs nothing at a 5s cadence.
final class IdleWatcher {

    static let shared = IdleWatcher()
    private var timer: Timer?

    /// Any HID input at all — kCGAnyInputEventType. Shared, because the
    /// slideshow's display-sleep deadline is measured against the same clock.
    static var systemIdleSeconds: Double {
        guard let any = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
    }

    func start() {
        stop()
        let t = Timer(timeInterval: 5, repeats: true) { _ in
            guard Prefs.autoStart, !SlideshowController.shared.isRunning else { return }
            // A run that ended at its display-sleep deadline must not start again
            // while the screen is still off: idle only grows from there, so this
            // would rebuild the slideshow every twelve seconds behind a sleeping,
            // locked display. Coming back resets the idle clock, and this guard.
            if let deadline = SlideshowController.shared.deadlineStopIdle,
               IdleWatcher.systemIdleSeconds >= deadline { return }
            // Don't relaunch straight back into a slideshow the user just left.
            guard Date().timeIntervalSince(SlideshowController.shared.lastStoppedAt) > 10 else { return }
            if IdleWatcher.systemIdleSeconds >= Prefs.idleMinutes * 60 {
                SlideshowController.shared.start(auto: true)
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
