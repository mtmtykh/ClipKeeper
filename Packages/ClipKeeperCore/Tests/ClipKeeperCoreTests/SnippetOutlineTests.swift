import Foundation
import Testing
@testable import ClipKeeperCore

@Suite struct SnippetOutlineTests {
    // フォルダ 1: 11, 12, 13 / フォルダ 2: 21, 22 / フォルダ 3: なし
    func outline() -> SnippetOutline {
        SnippetOutline(groups: [.init(folderID: 1, snippetIDs: [11, 12, 13]),
                                .init(folderID: 2, snippetIDs: [21, 22]),
                                .init(folderID: 3, snippetIDs: [])])
    }
    let all: Set<Int64> = [1, 2, 3]

    @Test func rowsHideClosedFolders() {
        let o = outline()
        #expect(o.rows(expanded: all).map(\.node) == [.folder(1), .snippet(11), .snippet(12), .snippet(13),
                                                      .folder(2), .snippet(21), .snippet(22), .folder(3)])
        #expect(o.rows(expanded: [2]).map(\.node) == [.folder(1), .folder(2), .snippet(21), .snippet(22), .folder(3)])
    }

    @Test func reorderInsideFolder() {
        var o = outline()
        // 13（行 3）を 11（行 1）の前へ
        let r = o.move([3], to: 1, expanded: all)
        #expect(r?.snippetOrders == [1: [13, 11, 12]])
        #expect(r?.movedToFolder.isEmpty == true)
    }

    @Test func moveSnippetToAnotherFolder() {
        var o = outline()
        // 12（行 2）を 21（行 5）と 22（行 6）の間へ
        let r = o.move([2], to: 6, expanded: all)
        #expect(r?.snippetOrders == [1: [11, 13], 2: [21, 12, 22]])
        #expect(r?.movedToFolder == [12: 2])
        #expect(o.folder(of: 12) == 2)
    }

    @Test func dropOnEmptyFolder() {
        var o = outline()
        // 11 を一番下（フォルダ 3 の下）へ
        let r = o.move([1], to: 8, expanded: all)
        #expect(r?.snippetOrders == [1: [12, 13], 3: [11]])
        #expect(r?.movedToFolder == [11: 3])
    }

    @Test func dropRightBelowFolderGoesToTop() {
        var o = outline()
        // 22（行 6）をフォルダ 1 のすぐ下（行 1 の前）へ
        let r = o.move([6], to: 1, expanded: all)
        #expect(r?.snippetOrders == [1: [22, 11, 12, 13], 2: [21]])
    }

    @Test func dropOnClosedFolderAppends() {
        var o = outline()
        // フォルダ 1 を閉じた一覧: [f1, f2, 21, 22, f3]。21（行 2）をフォルダ 1 の下（行 1 の前）へ
        let r = o.move([2], to: 1, expanded: [2, 3])
        #expect(r?.snippetOrders == [1: [11, 12, 13, 21], 2: [22]])
    }

    @Test func snippetAboveFirstFolderIsRejected() {
        var o = outline()
        #expect(o.move([1], to: 0, expanded: all) == nil)
        #expect(o == outline())
    }

    @Test func moveFolder() {
        var o = outline()
        // フォルダ 3（行 7）を一番上へ
        let r = o.move([7], to: 0, expanded: all)
        #expect(r?.folderOrder == [3, 1, 2])
        // フォルダ 1（行 0）を、フォルダ 2 の中身の下（フォルダ 3 の前）へ
        var p = outline()
        #expect(p.move([0], to: 7, expanded: all)?.folderOrder == [2, 1, 3])
    }

    @Test func mixedMoveIsRejected() {
        var o = outline()
        #expect(o.move([0, 1], to: 5, expanded: all) == nil)
    }
}

@Suite struct ClipySnippetImportTests {
    let xml = """
    <?xml version="1.0" encoding="UTF-8"?>
    <folders>
      <folder>
        <title>emoji</title>
        <snippets>
          <snippet><title>♻️リファクタリング</title><content>♻️</content></snippet>
          <snippet><title>複数行</title><content>1行目
    2行目 &amp; &lt;tag&gt;</content></snippet>
        </snippets>
      </folder>
      <folder>
        <title>code</title>
        <snippets></snippets>
      </folder>
    </folders>
    """

    @Test func parsesFoldersAndSnippets() throws {
        let folders = try ClipySnippetImport.parse(Data(xml.utf8))
        #expect(folders.count == 2)
        #expect(folders[0].title == "emoji")
        #expect(folders[0].snippets.map(\.title) == ["♻️リファクタリング", "複数行"])
        #expect(folders[0].snippets[1].content == "1行目\n2行目 & <tag>")
        #expect(folders[1].snippets.isEmpty)
        #expect(ClipySnippetImport.looksLikeClipy(Data(xml.utf8)))
    }

    @Test func rejectsOtherFiles() {
        #expect(throws: ClipySnippetImport.Failure.notClipyXML) { try ClipySnippetImport.parse(Data("{\"a\":1}".utf8)) }
        #expect(!ClipySnippetImport.looksLikeClipy(Data("{\"format\":\"x\"}".utf8)))
    }

    @Test func addsIntoStoreWithoutDuplicates() throws {
        let store = try makeSnippetStore()
        let folders = try ClipySnippetImport.parse(Data(xml.utf8))
        let first = try ClipySnippetImport.add(folders, to: store)
        #expect(first == .init(folders: 2, snippets: 2))
        // もう一度読んでも増えない
        let second = try ClipySnippetImport.add(folders, to: store)
        #expect(second == .init(folders: 0, snippets: 0))
        let emoji = try #require(try store.folders().first { $0.name == "emoji" })
        #expect(try store.snippets(folderId: emoji.id).map(\.title) == ["♻️リファクタリング", "複数行"])
    }
}
