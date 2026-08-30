import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var settings: SettingsWindowController?

    func applicationDidFinishLaunching(_ n: Notification) {
        Prefs.registerDefaults()

        // `application(_:open:)` alone is not reliably delivered to LSUIElement
        // accessory apps, so claim the GetURL Apple Event directly.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(remoteStart),
            name: Notification.Name("com.siddhesh.Lento.start"), object: nil)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(remoteStop),
            name: Notification.Name("com.siddhesh.Lento.stop"), object: nil)

        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleGetURL(_:withReply:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL))
        dlog("launched pid=\(ProcessInfo.processInfo.processIdentifier) args=\(CommandLine.arguments.dropFirst().joined(separator: " "))")

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.image = NSImage(systemSymbolName: "photo.on.rectangle.angled",
                              accessibilityDescription: "Lento")
            b.image?.isTemplate = true
        }

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Start Slideshow", action: #selector(startNow), keyEquivalent: "s"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Lento", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        menu.items.forEach { if $0.action != #selector(NSApplication.terminate(_:)) { $0.target = self } }
        statusItem.menu = menu

        IdleWatcher.shared.start()

        // `Lento --start` begins immediately. Handy for a hotkey or a Shortcut.
        if CommandLine.arguments.contains("--start") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.startNow() }
            return
        }
        if CommandLine.arguments.contains("--stop") {
            SlideshowController.shared.stop(); NSApp.terminate(nil); return
        }

        // First run has no folder, so there is nothing to show — open settings.
        if Prefs.folderPath.isEmpty { openSettings() }
    }

    /// `open -a Lento --args --start` only delivers arguments on a COLD launch;
    /// if the app is already running (the normal case for a menu-bar app) macOS
    /// drops them and just sends a reopen. So the real entry point is the URL
    /// scheme, which works either way.
    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach { route($0) }
    }

    @objc func handleGetURL(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: s) else { return }
        route(url)
    }

    private func route(_ url: URL) {
        guard url.scheme == "lento" else { return }
        let action = url.host ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        dlog("URL action '\(action)'")
        switch action {
        case "start":    startNow()
        case "stop":     SlideshowController.shared.stop()
        case "settings": openSettings()
        default:         break
        }
    }

    /// Double-clicking a menu-bar app otherwise looks like nothing happened.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    @objc private func remoteStart() { dlog("remote start received"); startNow() }
    @objc private func remoteStop()  { dlog("remote stop received"); SlideshowController.shared.stop() }

    @objc private func startNow() {
        SlideshowController.shared.start { [weak self] problem in
            guard let problem else { return }
            dlog("start failed: \(problem.prefix(60))")
            NSApp.activate(ignoringOtherApps: true)
            let a = NSAlert()
            a.messageText = "Can't start the slideshow"
            a.informativeText = problem
            a.runModal()
            self?.openSettings()
        }
    }

    @objc private func openSettings() {
        if settings == nil { settings = SettingsWindowController() }
        NSApp.activate(ignoringOtherApps: true)
        settings?.showWindow(nil)
        settings?.window?.makeKeyAndOrderFront(nil)
    }
}

// Launching the binary directly while an instance is already resident is the
// one trigger path that never touches LaunchServices. Signal it and exit.
let others = NSRunningApplication.runningApplications(withBundleIdentifier: "com.siddhesh.Lento")
    .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
if !others.isEmpty {
    let args = CommandLine.arguments
    if args.contains("--start") || args.contains("--stop") {
        let which = args.contains("--stop") ? "stop" : "start"
        dlog("signalling resident instance: \(which)")
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("com.siddhesh.Lento.\(which)"), object: nil,
            userInfo: nil, deliverImmediately: true)
        exit(0)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// Menu-bar only: no Dock icon, no app switcher entry.
app.setActivationPolicy(.accessory)
app.run()
