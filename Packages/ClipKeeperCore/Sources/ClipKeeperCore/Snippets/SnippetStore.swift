import Foundation
import GRDB

/// スニペットとフォルダの保存。どのスレッドから呼んでもよい。
public final class SnippetStore: @unchecked Sendable {
    public let database: AppDatabase
    public let imagesDirectory: URL
    private let fileManager = FileManager.default
    /// 中身が変わったとき（同期のきっかけ）。
    public var onChange: (@Sendable () -> Void)?

    public init(database: AppDatabase, imagesDirectory: URL) {
        self.database = database
        self.imagesDirectory = imagesDirectory
        try? fileManager.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
    }

    static func newUUID() -> String { UUID().uuidString.lowercased() }

    // MARK: - フォルダ

    public func folders() throws -> [SnippetFolder] {
        try database.writer.read { db in
            try SnippetFolder.order(Column("sortOrder"), Column("id")).fetchAll(db)
        }
    }

    /// フォルダが1つもなければ「定型文」を作る。
    @discardableResult
    public func ensureDefaultFolder(name: String) throws -> SnippetFolder {
        if let first = try folders().first { return first }
        return try createFolder(name: name)
    }

    @discardableResult
    public func createFolder(name: String, now: Date = Date()) throws -> SnippetFolder {
        let folder = try database.writer.write { db -> SnippetFolder in
            let next = (try Int.fetchOne(db, sql: "SELECT MAX(sortOrder) FROM snippet_folder") ?? -1) + 1
            var folder = SnippetFolder(id: nil, uuid: Self.newUUID(), name: name, sortOrder: next, createdAt: now, updatedAt: now)
            try folder.insert(db)
            return folder
        }
        changed()
        return folder
    }

    public func renameFolder(id: Int64, to name: String, now: Date = Date()) throws {
        try database.writer.write { db in
            try db.execute(sql: "UPDATE snippet_folder SET name = ?, updatedAt = ? WHERE id = ?", arguments: [name, now.timeIntervalSince1970, id])
        }
        changed()
    }

    public func reorderFolders(_ ids: [Int64], now: Date = Date()) throws {
        try database.writer.write { db in
            for (i, id) in ids.enumerated() {
                try db.execute(sql: "UPDATE snippet_folder SET sortOrder = ?, updatedAt = ? WHERE id = ?", arguments: [i, now.timeIntervalSince1970, id])
            }
        }
        changed()
    }

    /// フォルダを消す。中のスニペットと画像も消す。
    public func deleteFolder(id: Int64, now: Date = Date()) throws {
        let paths = try database.writer.write { db -> [String] in
            let snippets = try Snippet.filter(Column("folderId") == id).fetchAll(db)
            for s in snippets { try tombstone(db, uuid: s.uuid, entity: "snippet", at: now) }
            if let folder = try SnippetFolder.fetchOne(db, key: id) { try tombstone(db, uuid: folder.uuid, entity: "folder", at: now) }
            try db.execute(sql: "DELETE FROM snippet WHERE folderId = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM snippet_folder WHERE id = ?", arguments: [id])
            return snippets.compactMap(\.imagePath)
        }
        removeImages(paths)
        changed()
    }

    // MARK: - スニペット

    /// フォルダの中のスニペット（folderId が nil なら全部）。query で題名と本文を絞る。
    public func snippets(folderId: Int64?, query: String = "") throws -> [Snippet] {
        try database.writer.read { db in
            var request = Snippet.all()
            if let folderId { request = request.filter(Column("folderId") == folderId) }
            for token in query.split(whereSeparator: { $0.isWhitespace }) {
                let pattern = "%" + ClipFilter.escapeLike(String(token)) + "%"
                request = request.filter(sql: "(title LIKE ? ESCAPE '\\' OR text LIKE ? ESCAPE '\\')", arguments: [pattern, pattern])
            }
            if folderId == nil {
                return try request
                    .joining(optional: Snippet.belongsTo(SnippetFolder.self, using: ForeignKey(["folderId"])))
                    .order(sql: "(SELECT sortOrder FROM snippet_folder f WHERE f.id = snippet.folderId), snippet.sortOrder, snippet.id")
                    .fetchAll(db)
            }
            return try request.order(Column("sortOrder"), Column("id")).fetchAll(db)
        }
    }

    public func snippet(id: Int64) throws -> Snippet? {
        try database.writer.read { db in try Snippet.fetchOne(db, key: id) }
    }

    public func count() throws -> Int {
        try database.writer.read { db in try Snippet.fetchCount(db) }
    }

    @discardableResult
    public func createText(folderId: Int64, title: String, text: String, now: Date = Date()) throws -> Snippet {
        try insert(folderId: folderId, title: title, kind: .text, text: text, imagePath: nil, now: now)
    }

    @discardableResult
    public func createImage(folderId: Int64, title: String, png: Data, now: Date = Date()) throws -> Snippet {
        let name = Self.newUUID() + ".png"
        try png.write(to: imagesDirectory.appendingPathComponent(name), options: .atomic)
        do {
            return try insert(folderId: folderId, title: title, kind: .image, text: "", imagePath: name, now: now)
        } catch {
            removeImages([name])
            throw error
        }
    }

    private func insert(folderId: Int64, title: String, kind: SnippetKind, text: String, imagePath: String?, now: Date) throws -> Snippet {
        let snippet = try database.writer.write { db -> Snippet in
            let next = (try Int.fetchOne(db, sql: "SELECT MAX(sortOrder) FROM snippet WHERE folderId = ?", arguments: [folderId]) ?? -1) + 1
            var s = Snippet(id: nil, uuid: Self.newUUID(), folderId: folderId, title: title, kind: kind, text: text,
                            imagePath: imagePath, sortOrder: next, createdAt: now, updatedAt: now)
            try s.insert(db)
            return s
        }
        changed()
        return snippet
    }

    /// 題名・本文・フォルダを変える。
    public func update(_ snippet: Snippet, now: Date = Date()) throws {
        var s = snippet
        s.updatedAt = now
        try database.writer.write { db in try s.update(db) }
        changed()
    }

    public func delete(id: Int64, now: Date = Date()) throws {
        let path = try database.writer.write { db -> String? in
            guard let s = try Snippet.fetchOne(db, key: id) else { return nil }
            try tombstone(db, uuid: s.uuid, entity: "snippet", at: now)
            try s.delete(db)
            return s.imagePath
        }
        removeImages(path.map { [$0] } ?? [])
        changed()
    }

    public func reorder(_ ids: [Int64], now: Date = Date()) throws {
        try database.writer.write { db in
            for (i, id) in ids.enumerated() {
                try db.execute(sql: "UPDATE snippet SET sortOrder = ?, updatedAt = ? WHERE id = ?", arguments: [i, now.timeIntervalSince1970, id])
            }
        }
        changed()
    }

    public func imageURL(for snippet: Snippet) -> URL? {
        snippet.imagePath.map { imagesDirectory.appendingPathComponent($0) }
    }

    // MARK: - 書き出しと合わせ込み

    public func exportArchive(now: Date = Date()) throws -> SnippetArchive {
        try database.writer.read { db in
            let folders = try SnippetFolder.fetchAll(db)
            let byID = Dictionary(uniqueKeysWithValues: folders.compactMap { f in f.id.map { ($0, f.uuid) } })
            let items = try Snippet.fetchAll(db).map { s in
                SnippetArchive.Item(
                    uuid: s.uuid, folderUUID: s.folderId.flatMap { byID[$0] }, title: s.title, kind: s.kind, text: s.text,
                    imagePNG: s.imagePath.flatMap { try? Data(contentsOf: imagesDirectory.appendingPathComponent($0)) },
                    sortOrder: s.sortOrder, createdAt: s.createdAt, updatedAt: s.updatedAt)
            }
            let tombstones = try Row.fetchAll(db, sql: "SELECT uuid, deletedAt FROM sync_tombstone").map {
                SnippetArchive.Tombstone(uuid: $0["uuid"], deletedAt: Date(timeIntervalSince1970: $0["deletedAt"]))
            }
            return SnippetArchive(
                exportedAt: now,
                folders: folders.map { .init(uuid: $0.uuid, name: $0.name, sortOrder: $0.sortOrder, updatedAt: $0.updatedAt) },
                snippets: items, tombstones: tombstones)
        }
    }

    public struct MergeResult: Equatable, Sendable {
        public var added = 0
        public var updated = 0
        public var deleted = 0
        public var changed: Bool { added + updated + deleted > 0 }
    }

    /// ほかの Mac や書き出したファイルの中身を合わせる。1件ずつ、新しいほうを残す。
    /// 消した記録が項目より新しければ消す。
    @discardableResult
    public func merge(_ archive: SnippetArchive, notify: Bool = true) throws -> MergeResult {
        var result = MergeResult()
        var removedImages: [String] = []
        try database.writer.write { db in
            // 消した記録
            for t in archive.tombstones {
                let existing = try Double.fetchOne(db, sql: "SELECT deletedAt FROM sync_tombstone WHERE uuid = ?", arguments: [t.uuid])
                if existing == nil || existing! < t.deletedAt.timeIntervalSince1970 {
                    try db.execute(sql: "INSERT OR REPLACE INTO sync_tombstone (uuid, entity, deletedAt) VALUES (?, 'remote', ?)",
                                   arguments: [t.uuid, t.deletedAt.timeIntervalSince1970])
                }
                if let s = try Snippet.filter(Column("uuid") == t.uuid).fetchOne(db), s.updatedAt <= t.deletedAt {
                    try s.delete(db)
                    if let p = s.imagePath { removedImages.append(p) }
                    result.deleted += 1
                }
                if let f = try SnippetFolder.filter(Column("uuid") == t.uuid).fetchOne(db), f.updatedAt <= t.deletedAt {
                    let inner = try Snippet.filter(Column("folderId") == f.id).fetchAll(db)
                    removedImages += inner.compactMap(\.imagePath)
                    try db.execute(sql: "DELETE FROM snippet WHERE folderId = ?", arguments: [f.id])
                    try f.delete(db)
                    result.deleted += 1 + inner.count
                }
            }
            func isDeleted(_ uuid: String, after date: Date) throws -> Bool {
                guard let d = try Double.fetchOne(db, sql: "SELECT deletedAt FROM sync_tombstone WHERE uuid = ?", arguments: [uuid]) else { return false }
                return d >= date.timeIntervalSince1970
            }
            // フォルダ
            var folderIDs: [String: Int64] = [:]
            for f in try SnippetFolder.fetchAll(db) { folderIDs[f.uuid] = f.id }
            for remote in archive.folders where try !isDeleted(remote.uuid, after: remote.updatedAt) {
                if var local = try SnippetFolder.filter(Column("uuid") == remote.uuid).fetchOne(db) {
                    if remote.updatedAt > local.updatedAt {
                        local.name = remote.name
                        local.sortOrder = remote.sortOrder
                        local.updatedAt = remote.updatedAt
                        try local.update(db)
                        result.updated += 1
                    }
                } else {
                    var f = SnippetFolder(id: nil, uuid: remote.uuid, name: remote.name, sortOrder: remote.sortOrder,
                                          createdAt: remote.updatedAt, updatedAt: remote.updatedAt)
                    try f.insert(db)
                    folderIDs[f.uuid] = f.id
                    result.added += 1
                }
            }
            // スニペット
            for remote in archive.snippets where try !isDeleted(remote.uuid, after: remote.updatedAt) {
                let folderId = remote.folderUUID.flatMap { folderIDs[$0] }
                if var local = try Snippet.filter(Column("uuid") == remote.uuid).fetchOne(db) {
                    guard remote.updatedAt > local.updatedAt else { continue }
                    if let p = local.imagePath, remote.imagePNG != nil { removedImages.append(p) }
                    local.folderId = folderId ?? local.folderId
                    local.title = remote.title
                    local.kind = remote.kind
                    local.text = remote.text
                    local.sortOrder = remote.sortOrder
                    local.updatedAt = remote.updatedAt
                    if let png = remote.imagePNG { local.imagePath = try self.writeImage(png) }
                    try local.update(db)
                    result.updated += 1
                } else {
                    guard let folderId else { continue }
                    var s = Snippet(id: nil, uuid: remote.uuid, folderId: folderId, title: remote.title, kind: remote.kind,
                                    text: remote.text, imagePath: try remote.imagePNG.map(self.writeImage),
                                    sortOrder: remote.sortOrder, createdAt: remote.createdAt, updatedAt: remote.updatedAt)
                    try s.insert(db)
                    result.added += 1
                }
            }
        }
        removeImages(removedImages)
        if notify && result.changed { changed() }
        return result
    }

    private func writeImage(_ png: Data) throws -> String {
        let name = Self.newUUID() + ".png"
        try png.write(to: imagesDirectory.appendingPathComponent(name), options: .atomic)
        return name
    }

    private func tombstone(_ db: Database, uuid: String, entity: String, at date: Date) throws {
        try db.execute(sql: "INSERT OR REPLACE INTO sync_tombstone (uuid, entity, deletedAt) VALUES (?, ?, ?)",
                       arguments: [uuid, entity, date.timeIntervalSince1970])
    }

    private func removeImages(_ paths: [String]) {
        for p in paths { try? fileManager.removeItem(at: imagesDirectory.appendingPathComponent(p)) }
    }

    /// 表から参照されていない画像ファイルを消す。
    @discardableResult
    public func removeOrphanImages() throws -> Int {
        let known = Set(try database.writer.read { db in
            try String.fetchAll(db, sql: "SELECT imagePath FROM snippet WHERE imagePath IS NOT NULL")
        })
        var removed = 0
        for name in (try? fileManager.contentsOfDirectory(atPath: imagesDirectory.path)) ?? [] where !known.contains(name) && !name.hasPrefix(".") {
            try? fileManager.removeItem(at: imagesDirectory.appendingPathComponent(name))
            removed += 1
        }
        return removed
    }

    private func changed() {
        onChange?()
    }
}
