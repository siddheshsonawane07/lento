// Builds a real SlideshowView, feeds it real photos from the folder, and writes
// PNGs of the layer tree. Verifies aspect-fit, the crossfade and the Ken Burns
// transform without needing screen-recording permission.
import AppKit
import ImageIO

let folder = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1] : "/Users/siddhesh/Downloads/anime screensaver"
let outDir = "build/frames"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

Prefs.registerDefaults()

let W = 1600.0, H = 1000.0
let frame = NSRect(x: 0, y: 0, width: W, height: H)
let view = SlideshowView(frame: frame)
let win = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
win.contentView = view
view.layoutSubtreeIfNeeded()

let lib = PhotoLibrary()
lib.load(folder: URL(fileURLWithPath: folder))
print("library: \(lib.count) images")
guard !lib.isEmpty else { print("FAIL: empty library"); exit(1) }

func decode(_ u: URL) -> CGImage? {
    guard let s = CGImageSourceCreateWithURL(u as CFURL, nil) else { return nil }
    return CGImageSourceCreateThumbnailAtIndex(s, 0, [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 3200,
    ] as CFDictionary)
}

func spin(_ s: TimeInterval) {
    let end = Date().addingTimeInterval(s)
    while Date() < end { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02)) }
}

func snap(_ name: String) {
    guard let rep = view.bitmapImageRepForCachingDisplay(in: frame) else { return }
    view.cacheDisplay(in: frame, to: rep)
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    view.layer?.render(in: ctx.cgContext)   // layer tree, not just the NSView
    NSGraphicsContext.restoreGraphicsState()
    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: "\(outDir)/\(name).png"))
        print("  wrote \(outDir)/\(name).png")
    }
}

for i in 0..<3 {
    guard let u = lib.next(), let img = decode(u) else { continue }
    print("photo \(i): \(u.lastPathComponent)  \(img.width)x\(img.height)")
    view.present(img, hold: 12)
    spin(2.0)                 // let the 1.4s crossfade finish
    snap("photo\(i)")
}
print("OK")
