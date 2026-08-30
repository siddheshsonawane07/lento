import AppKit
import ImageIO
import QuartzCore

/// Owns the fullscreen windows, the advance timer and the "any input quits"
/// behaviour. One window per display, all showing the same photo.
final class SlideshowController {

    static let shared = SlideshowController()

    private var windows: [NSWindow] = []
    private var views: [SlideshowView] = []
    private var library = PhotoLibrary()
    private var advanceTimer: Timer?
    private var clockTimer: Timer?
    private var monitors: [Any] = []
    private var startedAt = Date()
    private var startCursor = NSPoint.zero
    private var scopedURL: URL?

    /// While the slideshow is up, macOS's own screen saver and display sleep
    /// are still counting down against the same idle clock, so they surface
    /// *on top* of it — two savers stacked. This assertion holds both off, and
    /// is released the moment the slideshow stops.
    private var activity: NSObjectProtocol?
    private var sleepTimer: Timer?

    /// True when IdleWatcher started this run rather than the user. Dismissing
    /// an unattended slideshow hands the screen back locked; dismissing one you
    /// started deliberately does not, because you are already sitting there.
    private var startedAutomatically = false

    /// Set when the slideshow is dismissed, so IdleWatcher cannot immediately
    /// restart it while the system idle timer is still above the threshold.
    private(set) var lastStoppedAt = Date.distantPast

    /// Idle seconds at the moment a run ended at its display-sleep deadline.
    /// The idle clock only grows from there, so IdleWatcher refuses to start
    /// again until it drops below this — which happens only when someone comes
    /// back and wakes the screen. Without it the slideshow rebuilds itself
    /// every twelve seconds behind a sleeping, locked display.
    private(set) var deadlineStopIdle: Double?

    private let loadQueue = DispatchQueue(label: "lento.imageload", qos: .userInitiated)

    var isRunning: Bool { !windows.isEmpty }

    // MARK: - Start

    /// Scanning happens off the main thread. A protected location such as
    /// ~/Downloads blocks on a Files & Folders prompt, and doing that on the
    /// main thread freezes the whole app — menu bar included — with no way out.
    func start(auto: Bool = false, completion: ((String?) -> Void)? = nil) {
        guard !isRunning else { completion?(nil); return }
        startedAutomatically = auto
        deadlineStopIdle = nil

        let path = Prefs.folderPath
        guard !path.isEmpty else { completion?("No folder chosen yet."); return }

        let folder = beginScopedAccess(path)
        dlog("  phase: scanning folder (async)")

        // If the scan has not returned quickly it is almost certainly sitting on
        // a permission prompt. Say so, rather than appearing to do nothing.
        var settled = false
        let watchdog = DispatchWorkItem {
            guard !settled else { return }
            settled = true
            dlog("  phase: scan timed out — likely awaiting TCC approval")
            completion?("Still waiting for permission to read:\n\(path)\n\n"
                + "macOS protects Downloads, Documents and Desktop. Approve the prompt, "
                + "or grant access in System Settings > Privacy & Security > "
                + "Files and Folders > Lento.\n\n"
                + "Re-picking the folder with Choose Folder\u{2026} also grants access.")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: watchdog)

        loadQueue.async { [weak self] in
            let lib = PhotoLibrary()
            lib.load(folder: folder)
            DispatchQueue.main.async {
                guard let self else { return }
                watchdog.cancel()
                guard !settled else { return }
                settled = true
                dlog("  phase: scanned \(lib.count)")
                guard !lib.isEmpty else {
                    completion?("No images found in:\n\(path)")
                    return
                }
                self.library = lib
                self.presentWindows()
                completion?(nil)
            }
        }
    }

    /// A folder picked through NSOpenPanel comes with a grant, and the bookmark
    /// keeps it across launches. A path written straight into defaults carries
    /// no grant — which is exactly how the Downloads hang happened.
    private func beginScopedAccess(_ path: String) -> URL {
        if let data = Prefs.folderBookmark {
            var stale = false
            if let u = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                relativeTo: nil, bookmarkDataIsStale: &stale),
               u.path == path {
                if u.startAccessingSecurityScopedResource() { scopedURL = u }
                return u
            }
        }
        return URL(fileURLWithPath: path)
    }

    private func presentWindows() {
        dlog("  phase: creating windows for \(NSScreen.screens.count) screen(s)")
        for screen in NSScreen.screens {
            let w = NSWindow(contentRect: screen.frame,
                             styleMask: [.borderless],
                             backing: .buffered, defer: false, screen: screen)
            // Above everything, including the Dock and menu bar.
            w.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            w.backgroundColor = .black
            w.isOpaque = true
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            let v = SlideshowView(frame: NSRect(origin: .zero, size: screen.frame.size))
            v.autoresizingMask = [.width, .height]
            w.contentView = v
            w.orderFrontRegardless()
            windows.append(w)
            views.append(v)
        }

        dlog("  phase: windows up")
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.idleDisplaySleepDisabled, .userInitiatedAllowingIdleSystemSleep],
            reason: "Lento slideshow on screen")
        armDisplaySleep()
        NSCursor.hide()
        startedAt = Date()
        startCursor = NSEvent.mouseLocation
        installInputMonitors()

        advance()   // first photo immediately
        let t = Timer(timeInterval: Prefs.interval, repeats: true) { [weak self] _ in
            self?.advance()
        }
        RunLoop.main.add(t, forMode: .common)
        advanceTimer = t

        if Prefs.showClock {
            views.forEach { $0.tickClock() }   // fill it now, not a second from now
            let c = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                self?.views.forEach { $0.tickClock() }
            }
            RunLoop.main.add(c, forMode: .common)
            clockTimer = c
        }
        dlog("slideshow started on \(windows.count) display(s), \(library.count) photos")
    }

    // MARK: - Stop

    func stop() {
        guard isRunning else { return }
        dlog("stop() — slideshow torn down")
        advanceTimer?.invalidate(); advanceTimer = nil
        clockTimer?.invalidate(); clockTimer = nil
        sleepTimer?.invalidate(); sleepTimer = nil
        removeInputMonitors()
        if let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
        scopedURL?.stopAccessingSecurityScopedResource()
        scopedURL = nil
        lastStoppedAt = Date()
        startedAutomatically = false
        NSCursor.unhide()
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        views.removeAll()
    }

    // MARK: - Display sleep

    /// Holding display sleep off is what stops anything layering over the
    /// slideshow, but it must not be held off forever. At the moment the
    /// display would have slept anyway, the slideshow tears down and hands the
    /// screen back.
    ///
    /// The deadline is measured against the *system* idle clock, because that
    /// is the clock powerd would have used — not against the slideshow, which
    /// only ever starts once `idleMinutes` has already elapsed. So a display
    /// that sleeps sooner than Lento starts leaves no window to show anything
    /// in, and the slideshow ends immediately. That is the setting's answer,
    /// not a bug.
    private func armDisplaySleep() {
        loadQueue.async { [weak self] in
            let timeout = SlideshowController.displaySleepTimeout()
            DispatchQueue.main.async {
                guard let self, self.isRunning else { return }
                guard timeout > 0 else {
                    dlog("  display sleep: never — runs until dismissed")
                    return
                }
                let remaining = max(0, timeout - IdleWatcher.systemIdleSeconds)
                dlog("  display sleeps in \(Int(remaining))s (timeout \(Int(timeout))s)")
                let t = Timer(timeInterval: remaining, repeats: false) { [weak self] _ in
                    dlog("display sleep deadline reached")
                    self?.stop()
                    self?.deadlineStopIdle = IdleWatcher.systemIdleSeconds
                    SlideshowController.sleepDisplayNow()
                }
                RunLoop.main.add(t, forMode: .common)
                self.sleepTimer = t
            }
        }
    }

    /// Seconds of idle before the display sleeps, on whichever power source is
    /// active; 0 means never. IOKit's preference readers are not in the public
    /// SDK, so this comes from `pmset -g`, which prints the settings actually
    /// in force. Off the main thread, like every other subprocess and scan.
    private static func displaySleepTimeout() -> Double {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["-g"]
        let pipe = Pipe()
        p.standardOutput = pipe
        guard (try? p.run()) != nil else { return 0 }
        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        p.waitUntilExit()
        for line in out.split(separator: "\n") where line.contains("displaysleep") {
            if let minutes = line.split(separator: " ").compactMap({ Double($0) }).first {
                return minutes * 60
            }
        }
        return 0
    }

    /// Shows the lock screen without blanking anything. Sleeping the display
    /// locks too, but by turning the screen off — and macOS then ignores input
    /// for several seconds, so dismissing a slideshow meant staring at black and
    /// pressing a second key before the password prompt arrived.
    ///
    /// There is no public API for this. `SACLockScreenImmediate` is what the
    /// Lock Screen menu item calls; if it ever goes away, sleeping the display
    /// still locks, just less pleasantly.
    private static func lockScreenNow() {
        typealias Lock = @convention(c) () -> Int32
        guard let h = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY),
              let sym = dlsym(h, "SACLockScreenImmediate") else {
            dlog("SACLockScreenImmediate unavailable — sleeping the display instead")
            sleepDisplayNow()
            return
        }
        _ = unsafeBitCast(sym, to: Lock.self)()
    }

    /// Dropping the assertion is not enough on its own — the display does not
    /// go dark the instant it disappears — so ask for sleep explicitly rather
    /// than hope, exactly as `pmset displaysleepnow` does. Used at the deadline,
    /// where the screen genuinely should be off; macOS then applies whatever
    /// lock delay the user has set to it.
    private static func sleepDisplayNow() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["displaysleepnow"]
        try? p.run()
    }

    // MARK: - Input dismissal

    private static func isMovement(_ t: NSEvent.EventType) -> Bool {
        t == .mouseMoved || t == .leftMouseDragged
    }

    private func installInputMonitors() {
        let mask: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown,
            .keyDown, .scrollWheel, .leftMouseDragged,
        ]
        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e -> NSEvent? in
            self?.handleInput("local", isMove: SlideshowController.isMovement(e.type))
            return nil
        }) { monitors.append(m) }

        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in
            self?.handleInput("global", isMove: SlideshowController.isMovement(e.type))
        }) { monitors.append(m) }
    }

    private func removeInputMonitors() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
    }

    /// Mouse *movement* is judged by distance, not by an event arriving. A
    /// fullscreen window appearing under a stationary cursor makes macOS
    /// synthesise mouseMoved, which used to dismiss the slideshow about a
    /// second after it started. Keys, clicks and scrolls dismiss at once.
    private func handleInput(_ kind: String, isMove: Bool) {
        let age = Date().timeIntervalSince(startedAt)
        guard age > 0.7 else { return }
        if isMove {
            let p = NSEvent.mouseLocation
            let moved = hypot(p.x - startCursor.x, p.y - startCursor.y)
            guard moved > 12 else { return }
            dlog("dismissed by mouse move \(Int(moved))pt at \(String(format: "%.1f", age))s")
        } else {
            dlog("dismissed by \(kind) input at \(String(format: "%.1f", age))s")
        }
        // Read it before stop() clears it. Lento's window only looks like a
        // screen saver — it is an ordinary window, and dismissing it would
        // otherwise drop a passer-by straight onto an unlocked desktop.
        let lock = startedAutomatically
        stop()
        if lock {
            dlog("locking — this run started on its own")
            SlideshowController.lockScreenNow()
        }
    }

    // MARK: - Advancing

    private func advance() {
        guard let url = library.next() else { return }
        let hold = Prefs.interval
        // Size to the largest display so one decode serves every screen.
        let maxPixels = Int((NSScreen.screens.map { max($0.frame.width, $0.frame.height) }.max() ?? 2560)
                            * (NSScreen.main?.backingScaleFactor ?? 2))

        loadQueue.async { [weak self] in
            guard let image = SlideshowController.decode(url, maxPixels: maxPixels) else { return }
            DispatchQueue.main.async {
                guard let self, self.isRunning else { return }
                dlog("  showing \(url.lastPathComponent) (\(image.width)x\(image.height))")
                self.views.forEach { $0.present(image, hold: hold) }
            }
        }
    }

    /// Decodes downscaled via ImageIO rather than NSImage, so a 40MP photo
    /// doesn't land a full-size bitmap in memory every interval. The transform
    /// flag applies EXIF orientation, otherwise phone shots come in sideways.
    private static func decode(_ url: URL, maxPixels: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }
}
