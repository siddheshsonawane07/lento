// Lists on-screen windows owned by a named process. Window *metadata* needs no
// screen-recording permission, so this can confirm the slideshow really came up.
import CoreGraphics
import Foundation

let target = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Lento"
guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
    print("could not read window list"); exit(1)
}
var n = 0
for w in list {
    guard let owner = w[kCGWindowOwnerName as String] as? String, owner == target else { continue }
    n += 1
    let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
    let layer = w[kCGWindowLayer as String] as? Int ?? -1
    let alpha = w[kCGWindowAlpha as String] as? Double ?? -1
    print("  window \(n): \(Int(b["Width"] as? Double ?? 0))x\(Int(b["Height"] as? Double ?? 0)) at (\(Int(b["X"] as? Double ?? 0)),\(Int(b["Y"] as? Double ?? 0)))  layer=\(layer)  alpha=\(alpha)")
}
print(n == 0 ? "NO on-screen windows owned by \(target)" : "\(n) on-screen window(s) for \(target)")
