import Foundation
import Testing
@testable import ClipKeeperCore

@Suite struct StoreTests {
    @Test func recordAndList() throws {
        let (store, _) = try makeStore()
        let t0 = Date(timeIntervalSince1970: 1_000)
        try store.record(.text("一つ目"), source: app, at: t0)
        try store.record(.text("二つ目"), source: app, at: t0.addingTimeInterval(1))
        let list = try store.summaries(filter: ClipFilter(), limit: 10)
        #expect(list.map(\.preview) == ["二つ目", "一つ目"])
        #expect(list[1].updatedAt == t0)
        let stored = try store.database.writer.read { db in try Double.fetchOne(db, sql: "SELECT updatedAt FROM clip WHERE id = ?", arguments: [list[1].id]) }
        #expect(stored == 1_000) // 日時は数値で保存される
        #expect(list[0].sourceBundleID == "com.example.app")
        #expect(list[0].charCount == 3)
    }

    @Test func duplicateMovesToTop() throws {
        let (store, _) = try makeStore()
        let t0 = Date(timeIntervalSince1970: 1_000)
        let first = try store.record(.text("同じ"), source: app, at: t0)
        try store.record(.text("別"), source: app, at: t0.addingTimeInterval(1))
        let again = try store.record(.text("同じ"), source: SourceApp(bundleID: "x.y", name: "Y"), at: t0.addingTimeInterval(2))
        #expect(again == .bumped(first.id))
        let list = try store.summaries(filter: ClipFilter(), limit: 10)
        #expect(list.map(\.preview) == ["同じ", "別"])
        #expect(list[0].sourceBundleID == "x.y")
        #expect(try store.count() == 2)
    }

    @Test func imageFileIsStoredAndDeleted() throws {
        let (store, _) = try makeStore()
        let capture = try #require(ClipCapture.image(sourceData: pngData(width: 30, height: 20)))
        #expect(capture.imageWidth == 30 && capture.imageHeight == 20)
        let id = try store.record(capture, source: app).id
        let item = try #require(try store.item(id: id))
        let url = try #require(store.imageURL(for: item))
        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(item.thumbnail != nil)
        try store.delete(ids: [id])
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try store.item(id: id) == nil)
    }

    @Test func pruneByAgeKeepsPinned() throws {
        let (store, _) = try makeStore()
        let now = Date(timeIntervalSince1970: 100 * 86_400)
        let old = try store.record(.text("古い"), source: app, at: now.addingTimeInterval(-40 * 86_400)).id
        let pinned = try store.record(.text("古いがピン"), source: app, at: now.addingTimeInterval(-40 * 86_400)).id
        try store.database.writer.write { db in try db.execute(sql: "UPDATE clip SET isPinned = 1 WHERE id = ?", arguments: [pinned]) }
        try store.record(.text("新しい"), source: app, at: now.addingTimeInterval(-1 * 86_400))
        let removed = try store.prune(policy: RetentionPolicy(textMaxAge: 30 * 86_400, imageMaxAge: nil, maxItems: nil), now: now)
        #expect(removed == 1)
        #expect(try store.item(id: old) == nil)
        #expect(try store.item(id: pinned) != nil)
    }

    @Test func imageRetentionIsSeparate() throws {
        let (store, _) = try makeStore()
        let now = Date(timeIntervalSince1970: 100 * 86_400)
        let image = try store.record(try #require(ClipCapture.image(sourceData: pngData())), source: app, at: now.addingTimeInterval(-3 * 86_400)).id
        let text = try store.record(.text("文字"), source: app, at: now.addingTimeInterval(-3 * 86_400)).id
        let imageURL = store.imageURL(for: try #require(try store.item(id: image)))!
        try store.prune(policy: RetentionPolicy(textMaxAge: 30 * 86_400, imageMaxAge: 86_400, maxItems: nil), now: now)
        #expect(try store.item(id: image) == nil)
        #expect(try store.item(id: text) != nil)
        #expect(!FileManager.default.fileExists(atPath: imageURL.path))
    }

    @Test func pruneByCountKeepsNewestAndPinned() throws {
        let (store, _) = try makeStore()
        let t0 = Date(timeIntervalSince1970: 1_000)
        var ids: [Int64] = []
        for i in 0..<50 { ids.append(try store.record(.text("項目\(i)"), source: app, at: t0.addingTimeInterval(Double(i))).id) }
        try store.database.writer.write { db in try db.execute(sql: "UPDATE clip SET isPinned = 1 WHERE id = ?", arguments: [ids[0]]) }
        let removed = try store.prune(policy: RetentionPolicy(textMaxAge: nil, imageMaxAge: nil, maxItems: 30), now: t0)
        #expect(removed == 19)
        #expect(try store.count() == 31)
        #expect(try store.item(id: ids[0]) != nil)      // ピン留め
        #expect(try store.item(id: ids[49]) != nil)     // 一番新しい
        #expect(try store.item(id: ids[19]) == nil)     // 古い
    }

    @Test func orphanImagesAreRemoved() throws {
        let (store, _) = try makeStore()
        let orphan = store.imagesDirectory.appendingPathComponent("orphan.png")
        try Data([1, 2, 3]).write(to: orphan)
        try store.record(try #require(ClipCapture.image(sourceData: pngData())), source: app)
        #expect(try store.removeOrphanImages() == 1)
        #expect(!FileManager.default.fileExists(atPath: orphan.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: store.imagesDirectory.path).count == 1)
    }

    @Test func deleteAllKeepsPinned() throws {
        let (store, _) = try makeStore()
        let a = try store.record(.text("a"), source: app).id
        try store.record(.text("b"), source: app)
        try store.database.writer.write { db in try db.execute(sql: "UPDATE clip SET isPinned = 1 WHERE id = ?", arguments: [a]) }
        try store.deleteAllUnpinned()
        #expect(try store.count() == 1)
    }

    @Test func fileSchemaReopens() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ck-\(UUID().uuidString)")
        let url = dir.appendingPathComponent("h.sqlite")
        do {
            let store = ClipStore(database: try AppDatabase.open(at: url), imagesDirectory: dir.appendingPathComponent("I"))
            try store.record(.text("残る"), source: app)
        }
        let store = ClipStore(database: try AppDatabase.open(at: url), imagesDirectory: dir.appendingPathComponent("I"))
        #expect(try store.summaries(filter: ClipFilter(query: "残る"), limit: 5).count == 1)
    }
}
