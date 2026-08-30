import AppKit

/// The Options… sheet. Built in code rather than a nib — a .saver assembled by
/// swiftc has no nib compiler in the loop, and this is a dozen controls.
final class ConfigSheetController: NSObject {

    private let prefs: Prefs
    private let onChange: () -> Void

    let window: NSWindow

    private let paletteButton = NSPopUpButton()
    private let hourButton = NSPopUpButton()
    private let secondsCheck = NSButton(checkboxWithTitle: "Show seconds", target: nil, action: nil)
    private let dateCheck = NSButton(checkboxWithTitle: "Show date", target: nil, action: nil)
    private let messageField = NSTextField(string: "")
    private let starSlider = NSSlider(value: 1, minValue: 0, maxValue: 2, target: nil, action: nil)
    private let sizeSlider = NSSlider(value: 1, minValue: 0.6, maxValue: 1.5, target: nil, action: nil)

    init(prefs: Prefs, onChange: @escaping () -> Void) {
        self.prefs = prefs
        self.onChange = onChange
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 350),
                          styleMask: [.titled],
                          backing: .buffered, defer: false)
        super.init()
        buildUI()
        loadValues()
    }

    private func buildUI() {
        window.title = "Nocturne"

        paletteButton.addItems(withTitles: Palette.allCases.map(\.title))
        hourButton.addItems(withTitles: ["12-hour", "24-hour"])
        messageField.placeholderString = "Optional — shown above the time"

        starSlider.numberOfTickMarks = 5
        starSlider.allowsTickMarkValuesOnly = false
        sizeSlider.numberOfTickMarks = 4

        let grid = NSGridView(views: [
            [label("Colour"),      paletteButton],
            [label("Clock"),       hourButton],
            [NSGridCell.emptyContentView, secondsCheck],
            [NSGridCell.emptyContentView, dateCheck],
            [label("Message"),     messageField],
            [label("Stars"),       starSlider],
            [label("Clock size"),  sizeSlider],
        ])
        grid.translatesAutoresizingMaskIntoConstraints = false
        grid.rowSpacing = 12
        grid.columnSpacing = 14
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .fill

        let credit = NSTextField(labelWithString: "Aurora, starfield and clock. Settings apply the next time the screen saver starts.")
        credit.font = .systemFont(ofSize: 11)
        credit.textColor = .secondaryLabelColor
        credit.lineBreakMode = .byWordWrapping
        credit.maximumNumberOfLines = 2
        credit.translatesAutoresizingMaskIntoConstraints = false

        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancel))
        cancel.bezelStyle = .rounded
        cancel.keyEquivalent = "\u{1b}"
        let ok = NSButton(title: "Done", target: self, action: #selector(done))
        ok.bezelStyle = .rounded
        ok.keyEquivalent = "\r"

        let buttons = NSStackView(views: [cancel, ok])
        buttons.orientation = .horizontal
        buttons.spacing = 12
        buttons.translatesAutoresizingMaskIntoConstraints = false

        let content = window.contentView!
        content.addSubview(grid)
        content.addSubview(credit)
        content.addSubview(buttons)

        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),

            credit.topAnchor.constraint(equalTo: grid.bottomAnchor, constant: 20),
            credit.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            credit.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),

            buttons.topAnchor.constraint(greaterThanOrEqualTo: credit.bottomAnchor, constant: 16),
            buttons.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            buttons.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),

            messageField.widthAnchor.constraint(greaterThanOrEqualToConstant: 260),
            starSlider.widthAnchor.constraint(greaterThanOrEqualToConstant: 260),
        ])
    }

    private func label(_ text: String) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.alignment = .right
        return l
    }

    private func loadValues() {
        paletteButton.selectItem(at: prefs.palette.rawValue)
        hourButton.selectItem(at: prefs.use24Hour ? 1 : 0)
        secondsCheck.state = prefs.showSeconds ? .on : .off
        dateCheck.state = prefs.showDate ? .on : .off
        messageField.stringValue = prefs.message
        starSlider.doubleValue = prefs.starDensity
        sizeSlider.doubleValue = prefs.clockScale
    }

    @objc private func done() {
        prefs.palette = Palette(rawValue: paletteButton.indexOfSelectedItem) ?? .midnight
        prefs.use24Hour = hourButton.indexOfSelectedItem == 1
        prefs.showSeconds = secondsCheck.state == .on
        prefs.showDate = dateCheck.state == .on
        prefs.message = messageField.stringValue
        prefs.starDensity = starSlider.doubleValue
        prefs.clockScale = sizeSlider.doubleValue
        prefs.flush()
        onChange()
        close()
    }

    @objc private func cancel() {
        loadValues()
        close()
    }

    private func close() {
        if let parent = window.sheetParent {
            parent.endSheet(window)
        } else {
            window.orderOut(nil)
        }
    }
}
