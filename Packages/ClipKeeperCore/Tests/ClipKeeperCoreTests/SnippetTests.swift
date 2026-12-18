import Foundation
import Testing
import GRDB
@testable import ClipKeeperCore

func makeSnippetStore() throws -> SnippetStore {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ck-snip-\(UUID().uuidString)")
    return SnippetStore(database: try AppDatabase.inMemory(), imagesDirectory: dir)
}

@Suite struct SnippetTests {
    @Test func foldersAndSnippets() throws {
        let store = try makeSnippetStore()
        let f1 = try store.ensureDefaultFolder(name: "定型文")
        #expect(try store.ensureDefaultFolder(name: "別").id == f1.id)
        let f2 = try store.createFolder(name: "メール")
        try store.createText(folderId: f1.id!, title: "", text: "お世話になっております。\n本文")
        try store.createText(folderId: f2.id!, title: "署名", text: "松本")
        #expect(try store.snippets(folderId: f1.id).map(\.displayTitle) == ["お世話になっております。"])
        #expect(try store.snippets(folderId: nil).map(\.title) == ["", "署名"])
        #expect(try store.snippets(folderId: nil, query: "松本").map(\.title) == ["署名"])
        try store.reorderFolders([f2.id!, f1.id!])
        #expect(try store.folders().map(\.name) == ["メール", "定型文"])
        #expect(try store.snippets(folderId: nil).map(\.title) == ["署名", ""])
        try store.renameFolder(id: f2.id!, to: "メール2")
        #expect(try store.folders().first?.name == "メール2")
    }

    @Test func deleteFolderRemovesSnippetsAndImages() throws {
        let store = try makeSnippetStore()
        let f = try store.createFolder(name: "画像")
        let s = try store.createImage(folderId: f.id!, title: "ロゴ", png: pngData())
        let url = try #require(store.imageURL(for: s))
        #expect(FileManager.default.fileExists(atPath: url.path))
        try store.deleteFolder(id: f.id!)
        #expect(try store.count() == 0)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func reorderSnippets() throws {
        let store = try makeSnippetStore()
        let f = try store.createFolder(name: "A")
        let a = try store.createText(folderId: f.id!, title: "a", text: "a")
        let b = try store.createText(folderId: f.id!, title: "b", text: "b")
        try store.reorder([b.id!, a.id!])
        #expect(try store.snippets(folderId: f.id).map(\.title) == ["b", "a"])
    }

    @Test func archiveRoundTripIntoEmptyStore() throws {
        let source = try makeSnippetStore()
        let f = try source.createFolder(name: "F")
        try source.createText(folderId: f.id!, title: "t", text: "本文")
        try source.createImage(folderId: f.id!, title: "img", png: pngData())
        let data = try source.exportArchive().encoded()

        let target = try makeSnippetStore()
        let result = try target.merge(try SnippetArchive.decode(data))
        #expect(result.added == 3)
        #expect(try target.snippets(folderId: nil).map(\.title).sorted() == ["img", "t"])
        let img = try #require(try target.snippets(folderId: nil).first { $0.kind == .image })
        #expect(FileManager.default.fileExists(atPath: target.imageURL(for: img)!.path))
        // もう一度読み込んでも増えない
        #expect(try target.merge(try SnippetArchive.decode(data)).changed == false)
    }

    @Test func mergeKeepsNewerPerSnippet() throws {
        let a = try makeSnippetStore()
        let t0 = Date(timeIntervalSince1970: 1_000)
        let f = try a.createFolder(name: "F", now: t0)
        let s1 = try a.createText(folderId: f.id!, title: "1", text: "古い", now: t0)
        let s2 = try a.createText(folderId: f.id!, title: "2", text: "古い", now: t0)
        let b = try makeSnippetStore()
        try b.merge(try a.exportArchive())

        // A では s1 を、B では s2 を直す
        var e1 = s1; e1.text = "Aで直した"
        try a.update(e1, now: t0.addingTimeInterval(10))
        var e2 = try #require(try b.snippets(folderId: nil).first { $0.uuid == s2.uuid })
        e2.text = "Bで直した"
        try b.update(e2, now: t0.addingTimeInterval(20))

        try a.merge(try b.exportArchive())
        try b.merge(try a.exportArchive())
        for store in [a, b] {
            let texts = try store.snippets(folderId: nil).map(\.text).sorted()
            #expect(texts == ["Aで直した", "Bで直した"])
        }
    }

    @Test func deletionPropagates() throws {
        let a = try makeSnippetStore()
        let t0 = Date(timeIntervalSince1970: 1_000)
        let f = try a.createFolder(name: "F", now: t0)
        let s = try a.createText(folderId: f.id!, title: "消す", text: "x", now: t0)
        let b = try makeSnippetStore()
        try b.merge(try a.exportArchive())
        try a.delete(id: s.id!, now: t0.addingTimeInterval(5))
        let result = try b.merge(try a.exportArchive())
        #expect(result.deleted == 1)
        #expect(try b.count() == 0)
        // 消したあとに古い版が来ても戻らない
        let stale = SnippetArchive(exportedAt: t0, folders: [.init(uuid: f.uuid, name: "F", sortOrder: 0, updatedAt: t0)],
                                   snippets: [.init(uuid: s.uuid, folderUUID: f.uuid, title: "消す", kind: .text, text: "x", imagePNG: nil,
                                                    sortOrder: 0, createdAt: t0, updatedAt: t0)], tombstones: [])
        try a.merge(stale)
        #expect(try a.count() == 0)
    }

    @Test func archiveRejectsOtherFiles() {
        #expect(throws: (any Error).self) { try SnippetArchive.decode(Data("{}".utf8)) }
        let wrong = #"{"format":"Other","version":1,"exportedAt":"2026-01-01T00:00:00Z","folders":[],"snippets":[],"tombstones":[]}"#
        #expect(throws: SnippetArchive.Failure.notSnippetFile) { try SnippetArchive.decode(Data(wrong.utf8)) }
    }

    @Test func temporaryHistoryIsSeparateAndDeletable() throws {
        let (store, _) = try makeStore()
        try store.record(.text("普段"), source: app)
        try store.record(.text("一時"), source: app, temporary: true)
        try store.record(.text("普段"), source: app, temporary: true) // 一時側には別に入る
        #expect(try store.summaries(filter: ClipFilter(temporary: false), limit: 10).map(\.preview) == ["普段"])
        #expect(try store.summaries(filter: ClipFilter(temporary: true), limit: 10).count == 2)
        try store.deleteTemporary()
        #expect(try store.count(temporary: true) == 0)
        #expect(try store.count(temporary: false) == 1)
    }
}

@Suite struct TemplateTests {
    @Test func parsesSpecSyntax() {
        #expect(Template.parse("拝啓 {{宛名}} 様") == [.literal("拝啓 "), .field(name: "宛名", defaultValue: nil), .literal(" 様")])
        #expect(Template.parse("{{宛名:田中}}") == [.field(name: "宛名", defaultValue: "田中")])
        #expect(Template.parse("{{日付:yyyy/MM/dd}}") == [.date(format: "yyyy/MM/dd")])
        #expect(Template.parse("{{時刻:HH:mm}}") == [.time(format: "HH:mm")])
        #expect(Template.parse("{{日付}}") == [.date(format: "yyyy/MM/dd")])
        #expect(Template.parse("{{クリップボード}}") == [.clipboard])
    }

    @Test func leavesNonSyntaxAlone() {
        #expect(Template.parse("a {{ b") == [.literal("a {{ b")])
        #expect(Template.parse("{{}}") == [.literal("{{}}")])
        #expect(!Template.isTemplate("ふつうの文"))
        #expect(Template.isTemplate("{{クリップボード}}"))
    }

    @Test func fieldsAreUniqueInOrder() {
        let fields = Template.fields(in: "{{宛名}}様 {{件名:ご相談}} {{宛名}} {{日付}}")
        #expect(fields == [.init(name: "宛名", defaultValue: nil), .init(name: "件名", defaultValue: "ご相談")])
    }

    @Test func renders() {
        var comps = DateComponents()
        comps.year = 2026; comps.month = 12; comps.day = 17; comps.hour = 9; comps.minute = 5
        comps.timeZone = TimeZone(identifier: "Asia/Tokyo")
        let now = Calendar(identifier: .gregorian).date(from: comps)!
        let out = Template.render("{{宛名}}様 {{件名:ご相談}} {{日付:yyyy/MM/dd}} {{時刻:HH:mm}} [{{クリップボード}}] {{宛名}}",
                                  values: ["宛名": "山田"], now: now, clipboard: "貼る文",
                                  timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        #expect(out == "山田様 ご相談 2026/12/17 09:05 [貼る文] 山田")
    }
}
