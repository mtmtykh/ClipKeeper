import Foundation
import GRDB

/// 履歴の1項目（表 `clip` の1行）。
public struct ClipItem: Codable, Equatable, Identifiable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "clip"
    public static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .timeIntervalSince1970 }
    public static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSince1970 }

    public var id: Int64?
    public var kind: ClipKind
    /// テキスト・URL・色の文字、ファイルは改行区切りのパス。画像は空。
    public var text: String
    /// 全文検索に入れる文字（4.9 の読み取り結果もここへ足す）。
    public var searchText: String
    /// 書式付きのデータ（RTF か HTML）。
    public var richData: Data?
    public var richType: String?
    public var contentHash: String
    public var charCount: Int
    public var sourceBundleID: String?
    public var sourceName: String?
    public var createdAt: Date
    /// 最後にコピーした日時。一覧はこの順に並ぶ。
    public var updatedAt: Date
    public var isPinned: Bool
    public var pinOrder: Int?
    /// 画像の本体ファイルの名前（画像フォルダからの相対）。
    public var imagePath: String?
    public var thumbnail: Data?
    public var imageWidth: Int?
    public var imageHeight: Int?
    public var fileSize: Int64?
    public var isTemporary: Bool

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }

    /// ファイルの項目のパスの一覧。
    public var fileURLs: [URL] {
        guard kind == .file else { return [] }
        return text.split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
    }
}

/// 一覧に出すための軽い形。本文は冒頭だけを持つ。
public struct ClipSummary: Decodable, Equatable, Identifiable, Sendable, FetchableRecord {
    public static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .timeIntervalSince1970 }

    public var id: Int64
    public var kind: ClipKind
    public var preview: String
    public var charCount: Int
    public var sourceBundleID: String?
    public var sourceName: String?
    public var updatedAt: Date
    public var isPinned: Bool
    public var thumbnail: Data?
    public var imageWidth: Int?
    public var imageHeight: Int?
    public var fileSize: Int64?

    static let selection = """
        id, kind, substr(text, 1, 1200) AS preview, charCount, sourceBundleID, sourceName,
        updatedAt, isPinned, thumbnail, imageWidth, imageHeight, fileSize
        """
}
