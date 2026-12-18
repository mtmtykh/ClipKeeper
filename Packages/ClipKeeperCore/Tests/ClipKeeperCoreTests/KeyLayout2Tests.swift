import Foundation
import Testing
@testable import ClipKeeperCore

struct KeyLayout2Tests {
    /// 1 つの文字は、押したまま選ぶ途中とパネルの ⌃ で同じ意味になる。
    @Test func sameLetterSameMeaning() {
        let b = KeyBindings.defaults
        for entry in HoldActionKeys().entries where entry.action != .pastePlain {
            #expect(b[entry.action]?.keyCode == entry.keyCode, "\(entry.action)")
            #expect(b[entry.action]?.modifiers == [.control])
        }
        // ⌃P は使わない（押したまま選ぶ途中の P は「書式なし」なので、別の意味を持たせない）
        #expect(b.panelAction(keyCode: KeyCodes.p, modifiers: [.control]) == nil)
    }

    @Test func oldDefaultsAreMigrated() throws {
        var old = AppSettings()
        old.keyBindings[.pasteBibFromDOI] = Shortcut(keyCode: KeyCodes.d, modifiers: [.control])
        old.keyBindings[.pasteLaTeX] = Shortcut(keyCode: KeyCodes.t, modifiers: [.control])
        old.keyBindings[.pasteCite] = Shortcut(keyCode: KeyCodes.k, modifiers: [.control])
        old.keyBindings[.pastePunctuation] = Shortcut(keyCode: KeyCodes.j, modifiers: [.control])
        // 自分で変えた割り当ては残す
        old.keyBindings[.pastePDFRepaired] = Shortcut(keyCode: KeyCodes.n, modifiers: [.control])
        old.version = 1
        let loaded = try SettingsIO.decode(SettingsIO.encode(old))
        #expect(loaded.keyBindings[.pasteBibFromDOI]?.keyCode == KeyCodes.k)
        #expect(loaded.keyBindings[.pasteLaTeX]?.keyCode == KeyCodes.j)
        #expect(loaded.keyBindings[.pasteCite]?.keyCode == KeyCodes.c)
        #expect(loaded.keyBindings[.pastePunctuation]?.keyCode == KeyCodes.comma)
        #expect(loaded.keyBindings[.pastePDFRepaired]?.keyCode == KeyCodes.n)
        #expect(loaded.version == AppSettings.currentVersion)
        #expect(loaded.keyBindings.conflicts().isEmpty)
    }

    @Test func currentVersionIsNotMigratedAgain() throws {
        var s = AppSettings()
        s.keyBindings[.pasteLaTeX] = Shortcut(keyCode: KeyCodes.t, modifiers: [.control])  // 版 2 で自分で選んだ
        let loaded = try SettingsIO.decode(SettingsIO.encode(s))
        #expect(loaded.keyBindings[.pasteLaTeX]?.keyCode == KeyCodes.t)
    }

    /// Word や Outlook の「書式を合わせて貼り付け」（⌥⇧⌘V）は、押したまま選ぶ操作に取られない。
    @Test func optionShiftCommandVPassesThrough() {
        var m = HoldSelectMachine(holdModifiers: [.command, .shift], advanceKey: KeyCodes.v, reverseKey: KeyCodes.up)
        let out = m.keyDown(KeyCodes.v, modifiers: [.command, .shift, .option], panelVisible: false)
        #expect(!out.swallow && out.command == nil)
        #expect(!m.isActive)
    }
}

struct DigitsMigrationTests {
    @Test func defaultIsCommandDigits() {
        #expect(KeyBindings.defaults[.pasteNth] == Shortcut(keyCode: Shortcut.digitsKeyCode, modifiers: [.command]))
        #expect(KeyBindings.defaults.panelAction(keyCode: 19, modifiers: [.command])?.index == 2)
        #expect(KeyBindings.defaults.panelAction(keyCode: 19, modifiers: []) == nil)
        #expect(KeyBindings.defaults.conflicts().isEmpty)
    }

    @Test func plainDigitsMigrateToCommandDigits() throws {
        var old = AppSettings()
        old.keyBindings[.pasteNth] = Shortcut(keyCode: Shortcut.digitsKeyCode)
        old.version = 2
        let loaded = try SettingsIO.decode(SettingsIO.encode(old))
        #expect(loaded.keyBindings[.pasteNth]?.modifiers == [.command])
    }

    @Test func customDigitsAreKept() throws {
        var old = AppSettings()
        old.keyBindings[.pasteNth] = Shortcut(keyCode: Shortcut.digitsKeyCode, modifiers: [.option])
        old.version = 2
        let loaded = try SettingsIO.decode(SettingsIO.encode(old))
        #expect(loaded.keyBindings[.pasteNth]?.modifiers == [.option])
    }
}
