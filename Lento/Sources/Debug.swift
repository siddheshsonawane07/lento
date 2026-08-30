import Foundation

/// Appends to ~/Library/Logs/Lento.log.
///
/// NSLog from an ad-hoc signed accessory app does not reliably reach the unified
/// log — `log show` came back empty while the app was plainly running — which is
/// what made the URL-delivery and TCC bugs so hard to see. A plain file always
/// works. A photo line is written every interval, so the file is capped: an
/// overnight run would otherwise add thousands of lines a night, forever.
private let logQueue = DispatchQueue(label: "lento.log")
private let maxLogBytes = 256 * 1024

func dlog(_ message: String) {
    let f = DateFormatter()
    f.dateFormat = "HH:mm:ss.SSS"
    let line = "\(f.string(from: Date()))  \(message)\n"
    let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Lento.log")

    logQueue.async {
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(Data(line.utf8))
            let size = h.offsetInFile
            try? h.close()
            // Keep the newest half rather than deleting outright, so a crash
            // right after a rotation still has recent context to read.
            if size > maxLogBytes,
               let all = try? String(contentsOf: url, encoding: .utf8) {
                let lines = all.split(separator: "\n", omittingEmptySubsequences: false)
                let kept = lines.suffix(lines.count / 2).joined(separator: "\n")
                try? kept.write(to: url, atomically: true, encoding: .utf8)
            }
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
