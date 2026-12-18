import Foundation
import Testing
@testable import ClipKeeperCore

@Suite struct SnippetFolderKeyTests {
    let ctrlE = Shortcut(keyCode: KeyCodes.e, modifiers: [.control])

    @Test func noneByDefault() {
        #expect(KeyBindings.defaults.snippetFolderShortcut(uuid: "A") == nil)
        #expect(KeyBindings.defaults.snippetFolderShortcuts.isEmpty)
    }

    @Test func setAndRemove() {
        var b = KeyBindings.defaults
        b.setSnippetFolderShortcut(ctrlE, uuid: "A")
        #expect(b.snippetFolderShortcut(uuid: "A") == ctrlE)
        #expect(b.snippetFolderShortcuts.map(\.uuid) == ["A"])
        b.setSnippetFolderShortcut(nil, uuid: "A")
        #expect(b.snippetFolderShortcut(uuid: "A") == nil)
        #expect(b.map["snippetFolder:A"] == nil)
    }

    @Test func survivesSettingsRoundTrip() throws {
        var settings = AppSettings()
        settings.keyBindings.setSnippetFolderShortcut(ctrlE, uuid: "A")
        let data = try JSONEncoder().encode(settings)
        let back = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(back.keyBindings.snippetFolderShortcut(uuid: "A") == ctrlE)
        // ふつうの操作の割り当ては変わらない
        #expect(back.keyBindings[.openPanel] == KeyBindings.defaults[.openPanel])
    }

    @Test func conflictsWithGlobalActionsAndOtherFolders() {
        var b = KeyBindings.defaults
        b.setSnippetFolderShortcut(ctrlE, uuid: "A")
        // 別のフォルダに同じキー
        #expect(b.conflicts(assigningFolder: ctrlE, uuid: "B").folders == ["A"])
        // 自分自身とは重ならない
        #expect(b.conflicts(assigningFolder: ctrlE, uuid: "A").folders.isEmpty)
        // 全体のキー（⌃⌘S など）と重なる
        let screen = KeyBindings.defaults[.captureScreenText]!
        #expect(b.conflicts(assigningFolder: screen, uuid: "B").actions == [.captureScreenText])
        // パネルの中だけのキー（⌃J など）とは重ならない
        let latex = KeyBindings.defaults[.pasteLaTeX]!
        #expect(b.conflicts(assigningFolder: latex, uuid: "B").actions.isEmpty)
        // 全体の操作に割り当てるときも、フォルダとの重なりが分かる
        #expect(b.folderConflicts(assigning: ctrlE, to: .colorPicker) == ["A"])
        #expect(b.folderConflicts(assigning: ctrlE, to: .pasteLaTeX).isEmpty)
    }
}
