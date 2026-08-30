import AppKit

/// Scans a folder for images and hands them out in order, or shuffled.
final class PhotoLibrary {

    private(set) var urls: [URL] = []
    private var order: [Int] = []
    private var cursor = 0

    static let extensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "gif", "tiff", "tif", "bmp", "webp"
    ]

    /// Recursive so subfolders count, but skips packages and hidden files.
    func load(folder: URL) {
        var found: [URL] = []
        let keys: [URLResourceKey] = [.isRegularFileKey, .isHiddenKey]
        if let e = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            for case let u as URL in e {
                guard PhotoLibrary.extensions.contains(u.pathExtension.lowercased()) else { continue }
                found.append(u)
            }
        }
        urls = found.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        reshuffle()
    }

    var isEmpty: Bool { urls.isEmpty }
    var count: Int { urls.count }

    func reshuffle() {
        order = Array(urls.indices)
        if Prefs.shuffle { order.shuffle() }
        cursor = 0
    }

    /// Walks the whole set before repeating, then reshuffles — so you never get
    /// the same photo twice in a row while others go unseen.
    func next() -> URL? {
        guard !order.isEmpty else { return nil }
        if cursor >= order.count { reshuffle() }
        defer { cursor += 1 }
        return urls[order[cursor]]
    }
}
