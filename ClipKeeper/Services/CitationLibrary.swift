import Foundation
import ClipKeeperCore

/// 設定で選んだ .bib ファイルを読み、変わったときだけ読み直す。
final class CitationLibrary: @unchecked Sendable {
    static let shared = CitationLibrary()
    private var cache: (path: String, modified: Date, entries: [BibEntry])?
    private let lock = NSLock()

    func entries(for settings: AcademicSettings) -> [BibEntry]? {
        guard let url = settings.bibFileURL else { return nil }
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        lock.lock(); defer { lock.unlock() }
        if let cache, cache.path == url.path, cache.modified == modified { return cache.entries }
        guard let text = try? String(contentsOf: url, encoding: .utf8), let entries = try? BibTeX.parse(text) else {
            AppLog.error(".bib ファイルを読めませんでした: \(url.path)")
            return nil
        }
        cache = (url.path, modified, entries)
        return entries
    }
}
