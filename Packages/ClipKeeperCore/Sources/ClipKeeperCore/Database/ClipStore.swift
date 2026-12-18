import Foundation
import GRDB

/// 履歴の保存・検索・削除を受け持つ。どのスレッドから呼んでもよい。
public final class ClipStore: @unchecked Sendable {
    public let database: AppDatabase
    public let imagesDirectory: URL
    private let fileManager = FileManager.default

    public init(database: AppDatabase, imagesDirectory: URL) {
        self.database = database
        self.imagesDirectory = imagesDirectory
        try? fileManager.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
    }

    public enum RecordResult: Equatable, Sendable {
        case inserted(Int64)
        /// 同じ内容があったので先頭へ移した。
        case bumped(Int64)

        public var id: Int64 {
            switch self {
            case .inserted(let id), .bumped(let id): return id
            }
        }
    }

    // MARK: - 記録

    /// 新しいコピーを記録する。同じ内容があれば日時を更新して先頭へ移す。
    @discardableResult
    public func record(_ capture: ClipCapture, source: SourceApp?, at date: Date = Date(), temporary: Bool = false) throws -> RecordResult {
        try database.writer.write { db in
            if var existing = try ClipItem
                .filter(Column("contentHash") == capture.contentHash && Column("isTemporary") == temporary)
                .fetchOne(db) {
                existing.updatedAt = date
                if let source {
                    existing.sourceBundleID = source.bundleID
                    existing.sourceName = source.name
                }
                try existing.update(db, columns: ["updatedAt", "sourceBundleID", "sourceName"])
                return .bumped(existing.id!)
            }

            var imagePath: String?
            if let imageData = capture.imageData {
                let name = UUID().uuidString + ".png"
                try imageData.write(to: imagesDirectory.appendingPathComponent(name), options: .atomic)
                imagePath = name
            }
            var item = ClipItem(
                id: nil, kind: capture.kind, text: capture.text, searchText: capture.searchText,
                richData: capture.richData, richType: capture.richType, contentHash: capture.contentHash,
                charCount: capture.charCount, sourceBundleID: source?.bundleID, sourceName: source?.name,
                createdAt: date, updatedAt: date, isPinned: false, pinOrder: nil, imagePath: imagePath,
                thumbnail: capture.thumbnail, imageWidth: capture.imageWidth, imageHeight: capture.imageHeight,
                fileSize: capture.fileSize, isTemporary: temporary)
            do {
                try item.insert(db)
            } catch {
                if let imagePath { try? self.fileManager.removeItem(at: self.imagesDirectory.appendingPathComponent(imagePath)) }
                throw error
            }
            return .inserted(item.id!)
        }
    }

    // MARK: - 読み出し

    /// 一覧の1ページ分。新しい順。
    public func summaries(filter: ClipFilter, limit: Int, offset: Int = 0) throws -> [ClipSummary] {
        let (whereSQL, arguments) = filter.whereClause()
        var args = arguments
        _ = args.append(contentsOf: [limit, offset])
        // ピン留めだけを出すときは、ドラッグで決めた順に並べる。
        let order = filter.pinned == true ? "pinOrder ASC, id ASC" : "updatedAt DESC, id DESC"
        return try database.writer.read { db in
            try ClipSummary.fetchAll(db, sql: """
                SELECT \(ClipSummary.selection) FROM clip
                WHERE \(whereSQL)
                ORDER BY \(order)
                LIMIT ? OFFSET ?
                """, arguments: args)
        }
    }

    /// 複数の項目を、渡した順のまま読む。
    public func items(ids: [Int64]) throws -> [ClipItem] {
        let found = try database.writer.read { db in try ClipItem.fetchAll(db, keys: ids) }
        let byID = Dictionary(found.map { ($0.id!, $0) }, uniquingKeysWith: { a, _ in a })
        return ids.compactMap { byID[$0] }
    }

    /// 履歴にあるコピー元のアプリと件数（多い順）。
    public func sourceApps(temporary: Bool = false) throws -> [(bundleID: String, name: String, count: Int)] {
        try database.writer.read { db in
            try Row.fetchAll(db, sql: """
                SELECT sourceBundleID, MAX(sourceName) AS name, COUNT(*) AS n FROM clip INDEXED BY clip_source2
                WHERE isTemporary = ? AND sourceBundleID IS NOT NULL
                GROUP BY sourceBundleID ORDER BY n DESC
                """, arguments: [temporary]).map { row in
                let id: String = row["sourceBundleID"]
                return (id, (row["name"] as String?) ?? id, row["n"])
            }
        }
    }

    // MARK: - ピン留め

    /// ピン留めを付けたり外したりする。付けたものは並びの最後に入る。
    public func setPinned(_ pinned: Bool, ids: [Int64]) throws {
        try database.writer.write { db in
            for id in ids {
                if pinned {
                    let isPinned = try Bool.fetchOne(db, sql: "SELECT isPinned FROM clip WHERE id = ?", arguments: [id]) ?? false
                    guard !isPinned else { continue }
                    let next = (try Int.fetchOne(db, sql: "SELECT MAX(pinOrder) FROM clip WHERE isPinned = 1") ?? -1) + 1
                    try db.execute(sql: "UPDATE clip SET isPinned = 1, pinOrder = ? WHERE id = ?", arguments: [next, id])
                } else {
                    try db.execute(sql: "UPDATE clip SET isPinned = 0, pinOrder = NULL WHERE id = ?", arguments: [id])
                }
            }
        }
    }

    /// ピン留めの並び順を、渡した順に付け直す。
    public func reorderPinned(_ ids: [Int64]) throws {
        try database.writer.write { db in
            for (index, id) in ids.enumerated() {
                try db.execute(sql: "UPDATE clip SET pinOrder = ? WHERE id = ? AND isPinned = 1", arguments: [index, id])
            }
        }
    }

    public func item(id: Int64) throws -> ClipItem? {
        try database.writer.read { db in try ClipItem.fetchOne(db, key: id) }
    }

    public func count(temporary: Bool = false) throws -> Int {
        try database.writer.read { db in
            try ClipItem.filter(Column("isTemporary") == temporary).fetchCount(db)
        }
    }

    public func imageURL(for item: ClipItem) -> URL? {
        item.imagePath.map { imagesDirectory.appendingPathComponent($0) }
    }

    // MARK: - 削除

    /// 項目を消す。画像の本体も一緒に消す。
    public func delete(ids: [Int64]) throws {
        guard !ids.isEmpty else { return }
        let paths = try database.writer.write { db -> [String] in
            try deleteRows(db, ids: ids)
        }
        removeImageFiles(paths)
    }

    /// 一時履歴をすべて消す（画像の本体も）。
    public func deleteTemporary() throws {
        let paths = try database.writer.write { db -> [String] in
            let ids = try Int64.fetchAll(db, sql: "SELECT id FROM clip WHERE isTemporary = 1")
            return try deleteRows(db, ids: ids)
        }
        removeImageFiles(paths)
    }

    /// ピン留め以外の履歴をすべて消す。
    public func deleteAllUnpinned() throws {
        let paths = try database.writer.write { db -> [String] in
            let ids = try Int64.fetchAll(db, sql: "SELECT id FROM clip WHERE isPinned = 0 AND isTemporary = 0")
            return try deleteRows(db, ids: ids)
        }
        removeImageFiles(paths)
    }

    /// 保存期間と件数の上限を超えた項目を消す。ピン留めと一時履歴は対象外。消した件数を返す。
    @discardableResult
    public func prune(policy: RetentionPolicy, now: Date = Date()) throws -> Int {
        let paths: [String]
        var removed = 0
        paths = try database.writer.write { db -> [String] in
            var ids: [Int64] = []
            if let age = policy.textMaxAge {
                ids += try Int64.fetchAll(db, sql: """
                    SELECT id FROM clip WHERE isPinned = 0 AND isTemporary = 0 AND kind != 'image' AND updatedAt < ?
                    """, arguments: [now.addingTimeInterval(-age).timeIntervalSince1970])
            }
            if let age = policy.imageMaxAge {
                ids += try Int64.fetchAll(db, sql: """
                    SELECT id FROM clip WHERE isPinned = 0 AND isTemporary = 0 AND kind = 'image' AND updatedAt < ?
                    """, arguments: [now.addingTimeInterval(-age).timeIntervalSince1970])
            }
            var paths = try deleteRows(db, ids: ids)
            removed += ids.count
            if let maxItems = policy.maxItems {
                let over = try Int64.fetchAll(db, sql: """
                    SELECT id FROM clip WHERE isPinned = 0 AND isTemporary = 0
                    ORDER BY updatedAt DESC, id DESC LIMIT -1 OFFSET ?
                    """, arguments: [max(0, maxItems)])
                paths += try deleteRows(db, ids: over)
                removed += over.count
            }
            return paths
        }
        removeImageFiles(paths)
        return removed
    }

    /// 表から参照されていない画像ファイルを消す。消した数を返す。
    @discardableResult
    public func removeOrphanImages() throws -> Int {
        let known = Set(try database.writer.read { db in
            try String.fetchAll(db, sql: "SELECT imagePath FROM clip WHERE imagePath IS NOT NULL")
        })
        let files = (try? fileManager.contentsOfDirectory(atPath: imagesDirectory.path)) ?? []
        var removed = 0
        for name in files where !known.contains(name) && !name.hasPrefix(".") {
            try? fileManager.removeItem(at: imagesDirectory.appendingPathComponent(name))
            removed += 1
        }
        return removed
    }

    private func deleteRows(_ db: Database, ids: [Int64]) throws -> [String] {
        var paths: [String] = []
        for chunk in stride(from: 0, to: ids.count, by: 500).map({ Array(ids[$0..<min($0 + 500, ids.count)]) }) {
            let list = chunk.map { _ in "?" }.joined(separator: ",")
            let args = StatementArguments(chunk)
            paths += try String.fetchAll(db, sql: "SELECT imagePath FROM clip WHERE imagePath IS NOT NULL AND id IN (\(list))", arguments: args)
            try db.execute(sql: "DELETE FROM clip WHERE id IN (\(list))", arguments: args)
        }
        return paths
    }

    private func removeImageFiles(_ paths: [String]) {
        for path in paths {
            try? fileManager.removeItem(at: imagesDirectory.appendingPathComponent(path))
        }
    }

    // MARK: - 文字の読み取り

    /// まだ読み取っていない画像（新しい順）。
    public func imagesAwaitingOCR(limit: Int) throws -> [(id: Int64, imagePath: String)] {
        try database.writer.read { db in
            try Row.fetchAll(db, sql: """
                SELECT id, imagePath FROM clip
                WHERE kind = 'image' AND imagePath IS NOT NULL
                  AND id NOT IN (SELECT clipId FROM ocr_result)
                ORDER BY updatedAt DESC LIMIT ?
                """, arguments: [limit]).map { ($0["id"], $0["imagePath"]) }
        }
    }

    public func ocrPendingCount() throws -> Int {
        try database.writer.read { db in
            try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM clip WHERE kind = 'image' AND imagePath IS NOT NULL
                  AND id NOT IN (SELECT clipId FROM ocr_result)
                """) ?? 0
        }
    }

    /// 読み取った文字を保存し、検索に入れる。
    public func saveOCR(clipID: Int64, text: String, level: RecognitionLevel, at date: Date = Date()) throws {
        try database.writer.write { db in
            guard try ClipItem.fetchOne(db, key: clipID) != nil else { return }
            try db.execute(sql: "INSERT OR REPLACE INTO ocr_result (clipId, text, recognizedAt, level) VALUES (?, ?, ?, ?)",
                           arguments: [clipID, text, date.timeIntervalSince1970, level.rawValue])
            try db.execute(sql: "UPDATE clip SET searchText = ? WHERE id = ?",
                           arguments: [ClipCapture.limited(text), clipID])
        }
    }

    public func ocrText(clipID: Int64) throws -> String? {
        try database.writer.read { db in
            try String.fetchOne(db, sql: "SELECT text FROM ocr_result WHERE clipId = ?", arguments: [clipID])
        }
    }

    // MARK: - 変換前の文（Raw）

    public func saveRaw(clipID: Int64, rawText: String) throws {
        try database.writer.write { db in
            try db.execute(sql: "INSERT OR REPLACE INTO clip_raw (clipId, rawText) VALUES (?, ?)", arguments: [clipID, rawText])
        }
    }

    public func rawText(clipID: Int64) throws -> String? {
        try database.writer.read { db in
            try String.fetchOne(db, sql: "SELECT rawText FROM clip_raw WHERE clipId = ?", arguments: [clipID])
        }
    }

    // MARK: - 秘密らしい項目を探す

    /// 文の項目のうち、秘密らしいもの（API キーなど）の id。ピン留めも含める（消すかは呼ぶ側が決める）。
    public func secretItemIDs() throws -> [Int64] {
        try database.writer.read { db in
            var ids: [Int64] = []
            let cursor = try Row.fetchCursor(db, sql: "SELECT id, text FROM clip WHERE kind IN ('text', 'url')")
            while let row = try cursor.next() {
                let text: String = row["text"]
                if SecretDetector.detect(text) != nil { ids.append(row["id"]) }
            }
            return ids
        }
    }

    // MARK: - 数式の2つの形

    public struct Formula: Equatable, Sendable {
        public var latex: String
        public var unicode: String
    }

    public func saveFormula(clipID: Int64, latex: String, unicode: String) throws {
        try database.writer.write { db in
            try db.execute(sql: "INSERT OR REPLACE INTO clip_formula (clipId, latex, unicode) VALUES (?, ?, ?)",
                           arguments: [clipID, latex, unicode])
        }
    }

    /// 項目ごとの数式の形（数式でない項目は入らない）。
    public func formulas(clipIDs: [Int64]) throws -> [Int64: Formula] {
        guard !clipIDs.isEmpty else { return [:] }
        return try database.writer.read { db in
            let rows = try Row.fetchAll(db, sql: "SELECT clipId, latex, unicode FROM clip_formula WHERE clipId IN (\(clipIDs.map { _ in "?" }.joined(separator: ",")))",
                                        arguments: StatementArguments(clipIDs))
            var out: [Int64: Formula] = [:]
            for r in rows { out[r["clipId"]] = Formula(latex: r["latex"], unicode: r["unicode"]) }
            return out
        }
    }

    // MARK: - URL の情報

    public struct URLMeta: Equatable, Sendable {
        public var title: String?
        public var summary: String?
        public var icon: Data?
        public var failed: Bool
    }

    /// まだ情報を取っていない URL（新しい順）。
    public func urlsAwaitingMeta(limit: Int) throws -> [(id: Int64, url: String)] {
        try database.writer.read { db in
            try Row.fetchAll(db, sql: """
                SELECT id, text FROM clip WHERE kind = 'url' AND id NOT IN (SELECT clipId FROM url_meta)
                ORDER BY updatedAt DESC LIMIT ?
                """, arguments: [limit]).map { ($0["id"], $0["text"]) }
        }
    }

    /// 取った情報を保存し、題名と説明も検索に入れる。
    public func saveURLMeta(clipID: Int64, title: String?, summary: String?, icon: Data?, failed: Bool, at date: Date = Date()) throws {
        try database.writer.write { db in
            guard let item = try ClipItem.fetchOne(db, key: clipID) else { return }
            try db.execute(sql: "INSERT OR REPLACE INTO url_meta (clipId, title, summary, icon, fetchedAt, failed) VALUES (?, ?, ?, ?, ?, ?)",
                           arguments: [clipID, title, summary, icon, date.timeIntervalSince1970, failed])
            let extra = [title, summary].compactMap { $0 }.joined(separator: "\n")
            if !extra.isEmpty {
                try db.execute(sql: "UPDATE clip SET searchText = ? WHERE id = ?",
                               arguments: [ClipCapture.limited(item.text + "\n" + extra), clipID])
            }
        }
    }

    public func urlMeta(clipIDs: [Int64]) throws -> [Int64: URLMeta] {
        guard !clipIDs.isEmpty else { return [:] }
        return try database.writer.read { db in
            let list = clipIDs.map { _ in "?" }.joined(separator: ",")
            var out: [Int64: URLMeta] = [:]
            for row in try Row.fetchAll(db, sql: "SELECT * FROM url_meta WHERE clipId IN (\(list))", arguments: StatementArguments(clipIDs)) {
                out[row["clipId"]] = URLMeta(title: row["title"], summary: row["summary"], icon: row["icon"], failed: row["failed"])
            }
            return out
        }
    }

    // MARK: - 試験データ用

    /// 大量の項目を一度に入れる（試験データを作る道具用）。
    public func insertBulk(_ items: [ClipItem]) throws {
        try database.writer.write { db in
            for var item in items {
                try item.insert(db)
            }
        }
    }
}
