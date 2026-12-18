import Foundation
import os

/// 不具合を調べるための記録。ファイルにも残し、設定の「情報」から書き出せる。
enum AppLog {
    private static let logger = Logger(subsystem: "dev.yumatsumoto.ClipKeeper", category: "app")
    private static let queue = DispatchQueue(label: "ClipKeeper.log")
    static var fileURL: URL { AppPaths.logs.appendingPathComponent("clipkeeper.log") }
    private static let maxBytes = 1_000_000

    static func info(_ message: String) { write("INFO", message); logger.info("\(message, privacy: .public)") }
    static func error(_ message: String) { write("ERROR", message); logger.error("\(message, privacy: .public)") }

    private static func write(_ level: String, _ message: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) [\(level)] \(message)\n"
        queue.async {
            let fm = FileManager.default
            try? fm.createDirectory(at: AppPaths.logs, withIntermediateDirectories: true)
            if let size = (try? fm.attributesOfItem(atPath: fileURL.path))?[.size] as? NSNumber, size.intValue > maxBytes {
                let old = AppPaths.logs.appendingPathComponent("clipkeeper.1.log")
                try? fm.removeItem(at: old)
                try? fm.moveItem(at: fileURL, to: old)
            }
            if let handle = try? FileHandle(forWritingTo: fileURL) {
                handle.seekToEndOfFile()
                handle.write(Data(line.utf8))
                try? handle.close()
            } else {
                try? Data(line.utf8).write(to: fileURL)
            }
        }
    }
}
