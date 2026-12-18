import Foundation
import Testing
@testable import ClipKeeperCore

@Suite struct SearchTests {
    func seeded() throws -> ClipStore {
        let (store, _) = try makeStore()
        let t0 = Date(timeIntervalSince1970: 1_000)
        let texts = ["明日の会議の資料を送ります", "クリップボード管理アプリ", "Hello World", "東京都千代田区",
                     "100% 完了_です", "会議室の予約"]
        for (i, t) in texts.enumerated() { try store.record(.text(t), source: app, at: t0.addingTimeInterval(Double(i))) }
        try store.record(.url("https://example.com/path"), source: SourceApp(bundleID: "com.apple.Safari", name: "Safari"), at: t0.addingTimeInterval(10))
        try store.record(.files([URL(fileURLWithPath: "/tmp/報告書2026.pdf")]), source: app, at: t0.addingTimeInterval(11))
        try store.record(.color("#FF8800"), source: app, at: t0.addingTimeInterval(12))
        return store
    }

    func search(_ store: ClipStore, _ q: String) throws -> [String] {
        try store.summaries(filter: ClipFilter(query: q), limit: 50).map(\.preview)
    }

    @Test func japanesePartialMatchWithTrigram() throws {
        let store = try seeded()
        #expect(try search(store, "ボード管理") == ["クリップボード管理アプリ"])
        #expect(try search(store, "千代田") == ["東京都千代田区"])
    }

    @Test func shortQueriesUseFallback() throws {
        let store = try seeded()
        #expect(try search(store, "会議") == ["会議室の予約", "明日の会議の資料を送ります"])
        #expect(try search(store, "東").count == 1)
        #expect(try search(store, "wo") == ["Hello World"])
    }

    @Test func caseInsensitive() throws {
        let store = try seeded()
        #expect(try search(store, "hello") == ["Hello World"])
        #expect(try search(store, "WORLD") == ["Hello World"])
    }

    @Test func multipleWordsAreAnded() throws {
        let store = try seeded()
        #expect(try search(store, "会議 資料") == ["明日の会議の資料を送ります"])
        #expect(try search(store, "会議 存在しない") == [])
    }

    @Test func likeSpecialCharactersAreEscaped() throws {
        let store = try seeded()
        #expect(try search(store, "%").count == 1)
        #expect(try search(store, "_").count == 1)
        #expect(try search(store, "\"会議").count == 0)
    }

    @Test func urlAndFileNameAreSearchable() throws {
        let store = try seeded()
        #expect(try search(store, "example") == ["https://example.com/path"])
        #expect(try search(store, "報告書") == ["/tmp/報告書2026.pdf"])
    }

    @Test func searchIndexFollowsDeletesAndUpdates() throws {
        let store = try seeded()
        let id = try store.summaries(filter: ClipFilter(query: "千代田"), limit: 1)[0].id
        try store.delete(ids: [id])
        #expect(try search(store, "千代田") == [])
        try store.database.writer.write { db in
            try db.execute(sql: "UPDATE clip SET searchText = searchText || ' 画像の文字' WHERE kind = 'color'")
        }
        #expect(try search(store, "画像の文字") == ["#FF8800"])
    }

    @Test func filters() throws {
        let store = try seeded()
        #expect(try store.summaries(filter: ClipFilter(kinds: [.url]), limit: 50).count == 1)
        #expect(try store.summaries(filter: ClipFilter(kinds: [.color, .file]), limit: 50).count == 2)
        #expect(try store.summaries(filter: ClipFilter(sourceBundleIDs: ["com.apple.Safari"]), limit: 50).count == 1)
        #expect(try store.summaries(filter: ClipFilter(kinds: [.text], minChars: 10), limit: 50).map(\.preview) == ["100% 完了_です", "Hello World", "クリップボード管理アプリ", "明日の会議の資料を送ります"])
        #expect(try store.summaries(filter: ClipFilter(kinds: [.text], maxChars: 6), limit: 50).count == 1)
    }

    @Test func paging() throws {
        let store = try seeded()
        let first = try store.summaries(filter: ClipFilter(), limit: 4)
        let second = try store.summaries(filter: ClipFilter(), limit: 4, offset: 4)
        #expect(first.count == 4 && second.count == 4)
        #expect(Set(first.map(\.id)).isDisjoint(with: second.map(\.id)))
    }
}
