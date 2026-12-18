import Foundation

/// 登録したフォルダの中身を、新しい順に並べる（中のフォルダには入らない）。
public enum RecentFiles {
    public struct Entry: Equatable, Identifiable, Sendable {
        public var url: URL
        public var date: Date
        public var size: Int64?
        public var isDirectory: Bool
        public var id: String { url.path }
    }

    public static func list(folders: [URL], limit: Int, fileManager: FileManager = .default) -> [Entry] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .addedToDirectoryDateKey, .fileSizeKey, .isDirectoryKey, .isHiddenKey]
        var entries: [Entry] = []
        for folder in folders {
            guard let items = try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                                    options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for url in items {
                guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isHidden != true else { continue }
                let date = [v.addedToDirectoryDate, v.contentModificationDate].compactMap { $0 }.max() ?? .distantPast
                entries.append(Entry(url: url, date: date, size: v.fileSize.map(Int64.init),
                                     isDirectory: v.isDirectory ?? false))
            }
        }
        entries.sort { $0.date > $1.date }
        return Array(entries.prefix(max(0, limit)))
    }
}
