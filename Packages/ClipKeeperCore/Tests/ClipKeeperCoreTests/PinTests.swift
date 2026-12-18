import Foundation
import GRDB
import Testing
@testable import ClipKeeperCore

@Suite struct PinTests {
    @Test func pinUnpinAndOrder() throws {
        let (store, _) = try makeStore()
        let t0 = Date(timeIntervalSince1970: 1_000)
        let a = try store.record(.text("A"), source: app, at: t0).id
        let b = try store.record(.text("B"), source: app, at: t0.addingTimeInterval(1)).id
        let c = try store.record(.text("C"), source: app, at: t0.addingTimeInterval(2)).id
        try store.setPinned(true, ids: [b])
        try store.setPinned(true, ids: [a])
        try store.setPinned(true, ids: [b]) // 二重に付けても順番は変わらない
        let pinned = try store.summaries(filter: ClipFilter(pinned: true), limit: 10)
        #expect(pinned.map(\.preview) == ["B", "A"])
        #expect(try store.summaries(filter: ClipFilter(pinned: false), limit: 10).map(\.id) == [c])

        try store.reorderPinned([a, b])
        #expect(try store.summaries(filter: ClipFilter(pinned: true), limit: 10).map(\.id) == [a, b])

        try store.setPinned(false, ids: [a])
        #expect(try store.summaries(filter: ClipFilter(pinned: true), limit: 10).map(\.id) == [b])
        #expect(try store.item(id: a)?.pinOrder == nil)
    }

    @Test func pinnedSurvivesPruneAndCopyAgain() throws {
        let (store, _) = try makeStore()
        let now = Date(timeIntervalSince1970: 100 * 86_400)
        let id = try store.record(.text("残す"), source: app, at: now.addingTimeInterval(-90 * 86_400)).id
        try store.setPinned(true, ids: [id])
        try store.prune(policy: RetentionPolicy(textMaxAge: 86_400, imageMaxAge: 86_400, maxItems: 30), now: now)
        #expect(try store.item(id: id) != nil)
        try store.record(.text("残す"), source: app, at: now)
        #expect(try store.item(id: id)?.isPinned == true)
    }

    @Test func itemsKeepRequestedOrder() throws {
        let (store, _) = try makeStore()
        let a = try store.record(.text("A"), source: app).id
        let b = try store.record(.text("B"), source: app).id
        #expect(try store.items(ids: [b, a, 999]).map(\.text) == ["B", "A"])
    }

    @Test func sourceAppsAreCounted() throws {
        let (store, _) = try makeStore()
        try store.record(.text("1"), source: SourceApp(bundleID: "a", name: "A"))
        try store.record(.text("2"), source: SourceApp(bundleID: "b", name: "B"))
        try store.record(.text("3"), source: SourceApp(bundleID: "b", name: "B"))
        try store.record(.text("4"), source: nil)
        let apps = try store.sourceApps()
        #expect(apps.map(\.bundleID) == ["b", "a"])
        #expect(apps.map(\.count) == [2, 1])
    }
}

@Suite struct PinnedSearchTests {
    @Test func pinnedSearchMatchesLikeMainSearch() throws {
        let (store, _) = try makeStore()
        let a = try store.record(.text("クリップボード管理"), source: app).id
        try store.record(.text("クリップボード以外"), source: app)
        try store.setPinned(true, ids: [a])
        #expect(try store.summaries(filter: ClipFilter(query: "ボード管理", pinned: true), limit: 10).map(\.id) == [a])
        #expect(try store.summaries(filter: ClipFilter(query: "ボード", pinned: false), limit: 10).count == 1)
        #expect(try store.summaries(filter: ClipFilter(query: "存在しない", pinned: true), limit: 10).isEmpty)
    }

    @Test func migrationV1ToV2KeepsData() throws {
        // 第1段階（v1）のデータベースを開いても、中身はそのまま使える
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ck-\(UUID().uuidString)")
        let url = dir.appendingPathComponent("h.sqlite")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        do {
            let queue = try DatabaseQueue(path: url.path)
            // v1 だけを当てる
            try AppDatabase.migrator.migrate(queue, upTo: "v1")
            try queue.write { db in
                try db.execute(sql: "INSERT INTO clip (kind, text, searchText, contentHash, createdAt, updatedAt, sourceBundleID, sourceName) VALUES ('text','古い','古い','h1',1,1,'a.b','AB')")
            }
        }
        let store = ClipStore(database: try AppDatabase.open(at: url), imagesDirectory: dir.appendingPathComponent("I"))
        #expect(try store.sourceApps().map(\.bundleID) == ["a.b"])
        #expect(try store.summaries(filter: ClipFilter(query: "古い"), limit: 5).count == 1)
    }
}
