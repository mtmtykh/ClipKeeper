import Testing
@testable import ClipKeeperCore

struct CheatSheetTests {
    @Test func defaultsAppear() {
        let html = CheatSheet.html(settings: AppSettings())
        #expect(html.contains("<kbd>⇧⌘V</kbd>") || html.contains("<kbd>⌘⇧V</kbd>"))
        #expect(html.contains("Markdown のリンク"))
        #expect(html.contains("<kbd>L</kbd></span><span class=\"d\">Markdown のリンク"))
        #expect(html.contains("<kbd>K</kbd></span><span class=\"d\">DOI・arXiv → BibTeX"))
        #expect(html.contains("両方の"))
        #expect(html.contains("未割り当て: 画面の数式をコピー、一時履歴モード、スニペットを開く"))
        #expect(!html.contains("いちばん使う"))
    }

    @Test func followsCurrentBindings() {
        var s = AppSettings()
        s.holdActionKeys.set(KeyCodes.n, for: .pasteMarkdownLink)
        s.keyBindings[.pin] = Shortcut(keyCode: KeyCodes.j, modifiers: [.command])
        s.general.holdSelectBothShiftsReverse = false
        let html = CheatSheet.html(settings: s)
        #expect(html.contains("<kbd>N</kbd></span><span class=\"d\">Markdown のリンク"))
        #expect(!html.contains("<kbd>L</kbd></span><span class=\"d\">Markdown のリンク"))
        #expect(html.contains("<kbd>⌘J</kbd>"))
        #expect(!html.contains("両方の"))
    }

    @Test func snippetFolderKeysAppear() {
        var s = AppSettings()
        s.keyBindings.setSnippetFolderShortcut(Shortcut(keyCode: KeyCodes.e, modifiers: [.control]), uuid: "A")
        s.keyBindings.setSnippetFolderShortcut(.modifierDoubleTap(.option), uuid: "B")
        let html = CheatSheet.html(settings: s, snippetFolders: [("A", "emoji"), ("B", "学籍番号"), ("C", "キーなし")])
        #expect(html.contains("スニペットのフォルダを開く"))
        #expect(html.contains("<kbd>⌃E</kbd></span><span class=\"d\">フォルダ「emoji」"))
        #expect(html.contains("<kbd>⌥</kbd>×2</span><span class=\"d\">フォルダ「学籍番号」"))
        #expect(!html.contains("キーなし"))
        // キーを決めたフォルダがなければ、帯ごと出さない
        #expect(!CheatSheet.html(settings: AppSettings(), snippetFolders: [("A", "emoji")]).contains("スニペットのフォルダを開く"))
    }

    @Test func unassignedHoldHidesSection() {
        var s = AppSettings()
        s.keyBindings[.holdSelect] = nil
        #expect(!CheatSheet.html(settings: s).contains("押したまま選んで貼る</h2>"))
    }

    @Test func escapesKeyNames() {
        #expect(CheatSheet.kbd("<&>") == "<kbd>&lt;&amp;&gt;</kbd>")
    }
}
