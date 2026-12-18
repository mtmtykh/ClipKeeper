import Foundation
import GRDB

/// 一覧の絞り込みの条件。
public struct ClipFilter: Equatable, Sendable {
    public var query: String
    public var kinds: Set<ClipKind>?
    public var minChars: Int?
    public var maxChars: Int?
    public var sourceBundleIDs: Set<String>?
    public var temporary: Bool
    /// nil はどちらも、true はピン留めだけ、false はピン留め以外。
    public var pinned: Bool?

    public init(query: String = "", kinds: Set<ClipKind>? = nil, minChars: Int? = nil, maxChars: Int? = nil,
                sourceBundleIDs: Set<String>? = nil, temporary: Bool = false, pinned: Bool? = nil) {
        self.query = query
        self.kinds = kinds
        self.minChars = minChars
        self.maxChars = maxChars
        self.sourceBundleIDs = sourceBundleIDs
        self.temporary = temporary
        self.pinned = pinned
    }

    /// 検索語以外の絞り込みがあるか。
    public var hasNarrowing: Bool {
        (kinds.map { !$0.isEmpty } ?? false) || minChars != nil || maxChars != nil || (sourceBundleIDs.map { !$0.isEmpty } ?? false)
    }

    /// trigram が扱える最短の長さ（Unicode の文字単位）。
    static let trigramMinLength = 3

    /// WHERE 句と引数を組み立てる。
    /// 3文字以上の語は FTS5 trigram で、2文字以下の語は LIKE で探す。
    func whereClause() -> (sql: String, arguments: StatementArguments) {
        var conditions = ["isTemporary = ?"]
        var arguments: StatementArguments = [temporary]

        let tokens = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        // ピン留めだけを探すときは件数が少ないので、索引を作り直さず LIKE で調べるほうが速い。
        let useFTS = pinned != true
        let longTokens = useFTS ? tokens.filter { $0.unicodeScalars.count >= Self.trigramMinLength } : []
        let shortTokens = useFTS ? tokens.filter { $0.unicodeScalars.count < Self.trigramMinLength } : tokens

        if !longTokens.isEmpty {
            let match = longTokens
                .map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
                .joined(separator: " AND ")
            conditions.append("id IN (SELECT rowid FROM clip_fts WHERE clip_fts MATCH ?)")
            _ = arguments.append(contentsOf: [match])
        }
        for token in shortTokens {
            conditions.append("searchText LIKE ? ESCAPE '\\'")
            _ = arguments.append(contentsOf: ["%" + Self.escapeLike(token) + "%"])
        }
        if let kinds, !kinds.isEmpty {
            let list = kinds.map { _ in "?" }.joined(separator: ",")
            conditions.append("kind IN (\(list))")
            _ = arguments.append(contentsOf: StatementArguments(kinds.map(\.rawValue).sorted()))
        }
        if let minChars {
            conditions.append("charCount >= ?")
            _ = arguments.append(contentsOf: [minChars])
        }
        if let maxChars {
            conditions.append("charCount <= ?")
            _ = arguments.append(contentsOf: [maxChars])
        }
        if let pinned {
            conditions.append("isPinned = ?")
            _ = arguments.append(contentsOf: [pinned])
        }
        if let ids = sourceBundleIDs, !ids.isEmpty {
            let list = ids.map { _ in "?" }.joined(separator: ",")
            conditions.append("sourceBundleID IN (\(list))")
            _ = arguments.append(contentsOf: StatementArguments(ids.sorted()))
        }
        return (conditions.joined(separator: " AND "), arguments)
    }

    static func escapeLike(_ s: String) -> String {
        var out = ""
        for ch in s {
            if ch == "%" || ch == "_" || ch == "\\" { out.append("\\") }
            out.append(ch)
        }
        return out
    }
}

/// 保存期間と件数の上限。nil は無期限・無制限。
public struct RetentionPolicy: Equatable, Sendable {
    public var textMaxAge: TimeInterval?
    public var imageMaxAge: TimeInterval?
    public var maxItems: Int?

    public init(textMaxAge: TimeInterval?, imageMaxAge: TimeInterval?, maxItems: Int?) {
        self.textMaxAge = textMaxAge
        self.imageMaxAge = imageMaxAge
        self.maxItems = maxItems
    }
}
