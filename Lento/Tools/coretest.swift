import AppKit
import ImageIO

let folder = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1] : "/Users/siddhesh/Downloads/anime screensaver"

var fails = 0
func check(_ ok: Bool, _ what: String, _ detail: String = "") {
    print("\(ok ? "PASS" : "FAIL")  \(what)\(detail.isEmpty ? "" : "  — \(detail)")")
    if !ok { fails += 1 }
}

// --- scanning -------------------------------------------------------------
let exts: Set<String> = ["jpg","jpeg","png","heic","heif","gif","tiff","tif","bmp","webp"]
var found: [URL] = []
if let e = FileManager.default.enumerator(at: URL(fileURLWithPath: folder),
        includingPropertiesForKeys: [.isRegularFileKey],
        options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
    for case let u as URL in e where exts.contains(u.pathExtension.lowercased()) { found.append(u) }
}
check(found.count == 13, "scanned 13 images", "got \(found.count)")
check(!found.contains { $0.lastPathComponent == ".DS_Store" }, ".DS_Store excluded")

// --- no-repeat ordering ---------------------------------------------------
// Walk the full set twice; every photo must appear exactly once per pass.
var order = Array(found.indices).shuffled()
var cursor = 0
func next() -> Int {
    if cursor >= order.count { order = Array(found.indices).shuffled(); cursor = 0 }
    defer { cursor += 1 }
    return order[cursor]
}
let pass1 = (0..<found.count).map { _ in next() }
let pass2 = (0..<found.count).map { _ in next() }
check(Set(pass1).count == found.count, "pass 1 covers every photo once")
check(Set(pass2).count == found.count, "pass 2 covers every photo once")

// --- decode ---------------------------------------------------------------
var decoded = 0, tooBig = 0
let maxPixels = 3200
for u in found {
    guard let src = CGImageSourceCreateWithURL(u as CFURL, nil),
          let img = CGImageSourceCreateThumbnailAtIndex(src, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
          ] as CFDictionary) else {
        print("      could not decode \(u.lastPathComponent)"); continue
    }
    decoded += 1
    if max(img.width, img.height) > maxPixels { tooBig += 1 }
}
check(decoded == found.count, "decoded every image", "\(decoded)/\(found.count)")
check(tooBig == 0, "all decodes respect the pixel cap", "\(tooBig) oversized")

print(fails == 0 ? "\nALL PASS" : "\n\(fails) FAILURE(S)")
exit(fails == 0 ? 0 : 1)
