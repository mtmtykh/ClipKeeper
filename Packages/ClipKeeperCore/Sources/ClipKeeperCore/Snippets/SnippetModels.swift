import Foundation
import GRDB

public struct SnippetFolder: Codable, Equatable, Identifiable, Hashable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "snippet_folder"
    public static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSince1970 }
    public static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSince1970 }

    public var id: Int64?
    public var uuid: String
    public var name: String
    public var sortOrder: Int
    public var createdAt: Date
    public var updatedAt: Date

    public mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

public enum SnippetKind: String, Codable, Sendable, DatabaseValueConvertible {
    case text
    case image
}

public struct Snippet: Codable, Equatable, Identifiable, Hashable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "snippet"
    public static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSince1970 }
    public static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSince1970 }

    public var id: Int64?
    public var uuid: String
    public var folderId: Int64?
    public var title: String
    public var kind: SnippetKind
    public var text: String
    /// 画像の本体ファイルの名前（スニペットの画像フォルダからの相対）。
    public var imagePath: String?
    public var sortOrder: Int
    public var createdAt: Date
    public var updatedAt: Date

    public mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }

    /// 一覧に出す名前（題名がなければ本文の1行目）。
    public var displayTitle: String {
        if !title.isEmpty { return title }
        return Self.defaultTitle(for: text)
    }

    public static func defaultTitle(for text: String, limit: Int = 40) -> String {
        let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return firstLine.count > limit ? String(firstLine.prefix(limit)) + "…" : firstLine
    }
}

/// 書き出し・読み込み・iCloud Drive の同期に使う形。画像は中に入れる。
public struct SnippetArchive: Codable, Equatable, Sendable {
    public static let formatName = "ClipKeeperSnippets"
    public static let currentVersion = 1

    public struct Folder: Codable, Equatable, Sendable {
        public var uuid: String
        public var name: String
        public var sortOrder: Int
        public var updatedAt: Date
    }

    public struct Item: Codable, Equatable, Sendable {
        public var uuid: String
        public var folderUUID: String?
        public var title: String
        public var kind: SnippetKind
        public var text: String
        public var imagePNG: Data?
        public var sortOrder: Int
        public var createdAt: Date
        public var updatedAt: Date
    }

    public struct Tombstone: Codable, Equatable, Sendable {
        public var uuid: String
        public var deletedAt: Date
    }

    public var format = SnippetArchive.formatName
    public var version = SnippetArchive.currentVersion
    public var exportedAt: Date
    public var folders: [Folder]
    public var snippets: [Item]
    public var tombstones: [Tombstone]

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        encoder.dataEncodingStrategy = .base64
        return try encoder.encode(self)
    }

    public enum Failure: Error, Equatable {
        case notSnippetFile
        case newerVersion(Int)
    }

    public static func decode(_ data: Data) throws -> SnippetArchive {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        decoder.dataDecodingStrategy = .base64
        let archive = try decoder.decode(SnippetArchive.self, from: data)
        guard archive.format == formatName else { throw Failure.notSnippetFile }
        guard archive.version <= currentVersion else { throw Failure.newerVersion(archive.version) }
        return archive
    }
}
