// Loads the built .saver the way macOS does, runs it through its real
// startAnimation() timer for a few wall-clock seconds, and writes PNG frames.
// Verifies bundle loading, the principal class, the timer path and the look.
//
//   ./build/render [bundle] [outDir] [w] [h] [palette] [message]
import AppKit
import ScreenSaver

let a = CommandLine.arguments
let bundlePath = a.count > 1 ? a[1] : "build/Nocturne.saver"
let outDir     = a.count > 2 ? a[2] : "build/preview"
let w          = a.count > 3 ? Int(a[3])! : 1600
let h          = a.count > 4 ? Int(a[4])! : 1000
let palette    = a.count > 5 ? Int(a[5])! : 0
let message    = a.count > 6 ? a[6] : ""

// Drive the saver's own defaults domain so we exercise the real settings path.
if let d = ScreenSaverDefaults(forModuleWithName: "com.siddhesh.Nocturne") {
    d.set(palette, forKey: "palette")
    d.set(message, forKey: "message")
    d.synchronize()
}

guard let bundle = Bundle(path: bundlePath) else {
    FileHandle.standardError.write("FAIL: no bundle at \(bundlePath)\n".data(using: .utf8)!); exit(1)
}
guard bundle.load() else {
    FileHandle.standardError.write("FAIL: bundle.load() returned false\n".data(using: .utf8)!); exit(1)
}
guard let cls = bundle.principalClass as? ScreenSaverView.Type else {
    FileHandle.standardError.write("FAIL: principalClass not a ScreenSaverView\n".data(using: .utf8)!); exit(1)
}
print("OK  principal class: \(cls)")

let frame = NSRect(x: 0, y: 0, width: w, height: h)
guard let view = cls.init(frame: frame, isPreview: false) else {
    FileHandle.standardError.write("FAIL: init returned nil\n".data(using: .utf8)!); exit(1)
}
print("OK  instantiated, animationTimeInterval = \(view.animationTimeInterval)")

// A window is needed for the view to be in a live hierarchy.
let win = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
win.contentView?.addSubview(view)

view.startAnimation()
print("OK  startAnimation() returned, isAnimating = \(view.isAnimating)")

try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func capture(_ name: String) {
    guard let rep = view.bitmapImageRepForCachingDisplay(in: frame) else { return }
    view.cacheDisplay(in: frame, to: rep)
    guard let png = rep.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: URL(fileURLWithPath: "\(outDir)/\(name).png"))
    print("    wrote \(outDir)/\(name).png")
}

// Spin the real run loop so the saver's own Timer drives the animation.
var frames = 0
func spin(_ seconds: TimeInterval) {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02))
    }
}

capture("t00")
spin(6);  capture("t06")
spin(14); capture("t20")

view.stopAnimation()
print("OK  stopAnimation() returned (exit is scheduled 65s out; we leave first)")
