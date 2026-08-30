// Instantiates the real settings window offscreen and lays it out, so Auto
// Layout conflicts or nil unwraps surface here rather than on first click.
import AppKit

Prefs.registerDefaults()
let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let c = SettingsWindowController()
guard let w = c.window else { print("FAIL: no window"); exit(1) }
w.setFrameOrigin(NSPoint(x: -10000, y: -10000))   // offscreen; don't flash at the user
w.orderFront(nil)
w.contentView?.layoutSubtreeIfNeeded()

let end = Date().addingTimeInterval(1.5)
while Date() < end { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02)) }

let cv = w.contentView!
print("window:      \(Int(w.frame.width))x\(Int(w.frame.height))")
print("subviews:    \(cv.subviews.count) root, \(cv.subviews.first?.subviews.count ?? 0) in stack")
print("fits:        \(cv.fittingSize.width >= 0 ? "laid out" : "?")  fitting=\(Int(cv.fittingSize.width))x\(Int(cv.fittingSize.height))")
print("ambiguous:   \(cv.hasAmbiguousLayout ? "YES — constraint problem" : "no")")
w.orderOut(nil)
print("OK")
