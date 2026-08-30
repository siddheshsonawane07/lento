import AppKit

/// Everything the slideshow needs, in UserDefaults. Plain standard defaults —
/// this is an app, not a screen saver plugin, so there is no ByHost weirdness.
enum Prefs {
    private static let d = UserDefaults.standard

    static func registerDefaults() {
        d.register(defaults: [
            "folderPath": "",
            "interval": 12.0,        // seconds per photo — the whole point of this app
            "shuffle": true,
            "kenBurns": true,
            "fadeSeconds": 1.4,
            "showClock": false,
            "idleMinutes": 5.0,
            "autoStart": true,
        ])
    }

    static var folderPath: String {
        get { d.string(forKey: "folderPath") ?? "" }
        set { d.set(newValue, forKey: "folderPath") }
    }
    /// Seconds each photo is held. macOS's own slideshow gives you no control
    /// over this at all; that is why this app exists.
    static var interval: Double {
        get { max(2, d.double(forKey: "interval")) }
        set { d.set(newValue, forKey: "interval") }
    }
    static var shuffle: Bool {
        get { d.bool(forKey: "shuffle") }
        set { d.set(newValue, forKey: "shuffle") }
    }
    static var kenBurns: Bool {
        get { d.bool(forKey: "kenBurns") }
        set { d.set(newValue, forKey: "kenBurns") }
    }
    static var fadeSeconds: Double {
        get { d.double(forKey: "fadeSeconds") }
        set { d.set(newValue, forKey: "fadeSeconds") }
    }
    static var showClock: Bool {
        get { d.bool(forKey: "showClock") }
        set { d.set(newValue, forKey: "showClock") }
    }
    static var idleMinutes: Double {
        get { max(1, d.double(forKey: "idleMinutes")) }
        set { d.set(newValue, forKey: "idleMinutes") }
    }
    static var autoStart: Bool {
        get { d.bool(forKey: "autoStart") }
        set { d.set(newValue, forKey: "autoStart") }
    }

    /// Security-scoped bookmark, so folder access survives relaunch without
    /// re-prompting. Sandboxing is off here, but bookmarks still resolve renames.
    static var folderBookmark: Data? {
        get { d.data(forKey: "folderBookmark") }
        set { d.set(newValue, forKey: "folderBookmark") }
    }
}
