import AppKit
import ServiceManagement

final class SettingsWindowController: NSWindowController {

    private let folderLabel = NSTextField(labelWithString: "No folder chosen")
    private let intervalSlider = NSSlider(value: 12, minValue: 2, maxValue: 120, target: nil, action: nil)
    private let intervalValue = NSTextField(labelWithString: "12s")
    private let idleSlider = NSSlider(value: 5, minValue: 1, maxValue: 60, target: nil, action: nil)
    private let idleValue = NSTextField(labelWithString: "5 min")
    private let shuffleCheck = NSButton(checkboxWithTitle: "Shuffle order", target: nil, action: nil)
    private let kenBurnsCheck = NSButton(checkboxWithTitle: "Slow zoom (Ken Burns)", target: nil, action: nil)
    private let clockCheck = NSButton(checkboxWithTitle: "Show clock", target: nil, action: nil)
    private let autoCheck = NSButton(checkboxWithTitle: "Start automatically when idle", target: nil, action: nil)
    private let loginCheck = NSButton(checkboxWithTitle: "Launch Lento at login", target: nil, action: nil)
    private let countLabel = NSTextField(labelWithString: "")

    convenience init() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 470),
                         styleMask: [.titled, .closable],
                         backing: .buffered, defer: false)
        w.title = "Lento"
        w.center()
        self.init(window: w)
        build()
        load()
    }

    private func build() {
        guard let content = window?.contentView else { return }

        let title = NSTextField(labelWithString: "Photo screensaver")
        title.font = .systemFont(ofSize: 19, weight: .semibold)
        let sub = NSTextField(labelWithString: "macOS gives you no control over how fast its slideshow changes photos. This does.")
        sub.font = .systemFont(ofSize: 11)
        sub.textColor = .secondaryLabelColor
        sub.lineBreakMode = .byWordWrapping
        sub.maximumNumberOfLines = 2

        let chooseButton = NSButton(title: "Choose Folder…", target: self, action: #selector(chooseFolder))
        chooseButton.bezelStyle = .rounded
        folderLabel.lineBreakMode = .byTruncatingMiddle
        folderLabel.textColor = .secondaryLabelColor
        folderLabel.font = .systemFont(ofSize: 11)
        countLabel.font = .systemFont(ofSize: 11)
        countLabel.textColor = .secondaryLabelColor

        intervalSlider.target = self; intervalSlider.action = #selector(intervalChanged)
        intervalSlider.isContinuous = true
        idleSlider.target = self; idleSlider.action = #selector(idleChanged)
        idleSlider.isContinuous = true
        intervalValue.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        idleValue.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)

        for c in [shuffleCheck, kenBurnsCheck, clockCheck, autoCheck, loginCheck] {
            c.target = self; c.action = #selector(toggleChanged)
        }

        let folderRow = NSStackView(views: [chooseButton, folderLabel])
        folderRow.orientation = .horizontal; folderRow.spacing = 10
        let intervalRow = NSStackView(views: [intervalSlider, intervalValue])
        intervalRow.orientation = .horizontal; intervalRow.spacing = 10
        let idleRow = NSStackView(views: [idleSlider, idleValue])
        idleRow.orientation = .horizontal; idleRow.spacing = 10
        intervalValue.widthAnchor.constraint(equalToConstant: 56).isActive = true
        idleValue.widthAnchor.constraint(equalToConstant: 56).isActive = true

        let grid = NSGridView(views: [
            [label("Photos"),        folderRow],
            [NSGridCell.emptyContentView, countLabel],
            [label("Seconds each"),  intervalRow],
            [label("Start after"),   idleRow],
            [NSGridCell.emptyContentView, shuffleCheck],
            [NSGridCell.emptyContentView, kenBurnsCheck],
            [NSGridCell.emptyContentView, clockCheck],
            [NSGridCell.emptyContentView, autoCheck],
            [NSGridCell.emptyContentView, loginCheck],
        ])
        grid.rowSpacing = 10
        grid.columnSpacing = 14
        grid.column(at: 0).xPlacement = .trailing
        grid.translatesAutoresizingMaskIntoConstraints = false

        let preview = NSButton(title: "Preview Now", target: self, action: #selector(previewNow))
        preview.bezelStyle = .rounded
        preview.keyEquivalent = "\r"
        let quit = NSButton(title: "Quit Lento", target: NSApp, action: #selector(NSApplication.terminate(_:)))
        quit.bezelStyle = .rounded
        let hint = NSTextField(labelWithString: "Move the mouse or press a key to exit the slideshow.")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .tertiaryLabelColor

        let buttons = NSStackView(views: [quit, NSView(), preview])
        buttons.orientation = .horizontal
        buttons.spacing = 12

        let stack = NSStackView(views: [title, sub, grid, hint, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 22),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -20),
            buttons.widthAnchor.constraint(equalTo: stack.widthAnchor),
            sub.widthAnchor.constraint(equalTo: stack.widthAnchor),
            intervalSlider.widthAnchor.constraint(greaterThanOrEqualToConstant: 300),
            idleSlider.widthAnchor.constraint(greaterThanOrEqualToConstant: 300),
        ])
    }

    private func label(_ s: String) -> NSTextField {
        let l = NSTextField(labelWithString: s)
        l.alignment = .right
        return l
    }

    private func load() {
        folderLabel.stringValue = Prefs.folderPath.isEmpty
            ? "No folder chosen" : (Prefs.folderPath as NSString).abbreviatingWithTildeInPath
        intervalSlider.doubleValue = Prefs.interval
        idleSlider.doubleValue = Prefs.idleMinutes
        shuffleCheck.state = Prefs.shuffle ? .on : .off
        kenBurnsCheck.state = Prefs.kenBurns ? .on : .off
        clockCheck.state = Prefs.showClock ? .on : .off
        autoCheck.state = Prefs.autoStart ? .on : .off
        loginCheck.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        updateLabels()
        updateCount()
    }

    private func updateLabels() {
        intervalValue.stringValue = "\(Int(intervalSlider.doubleValue))s"
        idleValue.stringValue = "\(Int(idleSlider.doubleValue)) min"
    }

    private func updateCount() {
        guard !Prefs.folderPath.isEmpty else { countLabel.stringValue = ""; return }
        let lib = PhotoLibrary()
        lib.load(folder: URL(fileURLWithPath: Prefs.folderPath))
        countLabel.stringValue = lib.isEmpty
            ? "⚠︎ No images found in that folder"
            : "\(lib.count) image\(lib.count == 1 ? "" : "s") found"
    }

    // MARK: - Actions

    @objc private func chooseFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.allowsMultipleSelection = false
        p.prompt = "Use Folder"
        if p.runModal() == .OK, let url = p.url {
            Prefs.folderPath = url.path
            Prefs.folderBookmark = try? url.bookmarkData(options: .withSecurityScope,
                                                         includingResourceValuesForKeys: nil,
                                                         relativeTo: nil)
            folderLabel.stringValue = (url.path as NSString).abbreviatingWithTildeInPath
            updateCount()
        }
    }

    @objc private func intervalChanged() {
        Prefs.interval = intervalSlider.doubleValue.rounded()
        updateLabels()
    }

    @objc private func idleChanged() {
        Prefs.idleMinutes = idleSlider.doubleValue.rounded()
        updateLabels()
    }

    @objc private func toggleChanged(_ sender: NSButton) {
        Prefs.shuffle = shuffleCheck.state == .on
        Prefs.kenBurns = kenBurnsCheck.state == .on
        Prefs.showClock = clockCheck.state == .on
        Prefs.autoStart = autoCheck.state == .on
        if sender === loginCheck {
            do {
                if loginCheck.state == .on { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch {
                loginCheck.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
                let a = NSAlert()
                a.messageText = "Couldn't change the login item"
                a.informativeText = error.localizedDescription
                a.runModal()
            }
        }
    }

    @objc private func previewNow() {
        window?.orderOut(nil)
        // Let the settings window finish hiding, or its dismissal counts as input.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            SlideshowController.shared.start { problem in
                guard let problem else { return }
                NSApp.activate(ignoringOtherApps: true)
                let a = NSAlert()
                a.messageText = "Can't start the slideshow"
                a.informativeText = problem
                a.runModal()
            }
        }
    }
}
