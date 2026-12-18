import Foundation
import Testing
@testable import ClipKeeperCore

@Suite struct KeyBindingTests {
    @Test func defaultsHaveNoConflicts() {
        #expect(KeyBindings.defaults.conflicts() == [])
    }

    @Test func detectsConflictAcrossScopes() {
        var k = KeyBindings.defaults
        k[.toggleTemporaryMode] = Shortcut(keyCode: KeyCodes.p, modifiers: [.command])
        #expect(k.conflicts() == [KeyConflict(first: .toggleTemporaryMode, second: .pin)])
    }

    @Test func conflictsWhenAssigning() {
        let k = KeyBindings.defaults
        #expect(k.conflicts(assigning: Shortcut(keyCode: KeyCodes.e, modifiers: [.command]), to: .pin) == [.edit])
        #expect(k.conflicts(assigning: Shortcut(keyCode: KeyCodes.e, modifiers: [.command]), to: .edit) == [])
        #expect(k.conflicts(assigning: Shortcut(keyCode: KeyCodes.e, modifiers: [.command, .shift]), to: .pin) == [])
    }

    @Test func openPanelAndHoldSelectMayShare() {
        let k = KeyBindings.defaults
        #expect(k[.openPanel] == k[.holdSelect])
        #expect(k.conflicts(assigning: k[.openPanel]!, to: .holdSelect) == [])
    }

    @Test func digitsOverlapWithDigitKeys() {
        var k = KeyBindings.defaults
        k[.expand] = Shortcut(keyCode: 20, modifiers: [.command]) // 「⌘3」
        #expect(k.conflicts().contains(KeyConflict(first: .expand, second: .pasteNth)))
        k[.expand] = Shortcut(keyCode: 20)
        #expect(k.conflicts() == [])
    }

    @Test func doublePressDiffersFromSinglePress() {
        #expect(!KeyBindings.overlaps(Shortcut(keyCode: KeyCodes.c, modifiers: [.command], doublePress: true),
                                      Shortcut(keyCode: KeyCodes.c, modifiers: [.command])))
    }

    @Test func unassignedNeverConflicts() {
        var k = KeyBindings.defaults
        k[.pin] = nil
        #expect(k.conflicts(assigning: Shortcut(keyCode: KeyCodes.p, modifiers: [.command]), to: .edit) == [])
    }

    @Test func panelLookup() {
        let k = KeyBindings.defaults
        #expect(k.panelAction(keyCode: KeyCodes.returnKey, modifiers: [])?.action == .paste)
        #expect(k.panelAction(keyCode: KeyCodes.keypadEnter, modifiers: [])?.action == .paste)
        #expect(k.panelAction(keyCode: KeyCodes.returnKey, modifiers: [.option])?.action == .pastePlain)
        let nth = k.panelAction(keyCode: 21, modifiers: [.command])
        #expect(nth?.action == .pasteNth && nth?.index == 4)
        #expect(k.panelAction(keyCode: KeyCodes.delete, modifiers: [.command])?.action == .deleteItem)
        #expect(k.panelAction(keyCode: KeyCodes.zero, modifiers: []) == nil)
    }

    @Test func commonKeyWarnings() {
        #expect(KeyBindings.commonUse(of: Shortcut(keyCode: 21, modifiers: [.command, .shift])) == .screenshot)
        #expect(KeyBindings.commonUse(of: Shortcut(keyCode: KeyCodes.v, modifiers: [.command, .shift])) == .pasteAndMatchStyle)
        #expect(KeyBindings.commonUse(of: Shortcut(keyCode: KeyCodes.space, modifiers: [.command])) == .spotlight)
        #expect(KeyBindings.commonUse(of: Shortcut(keyCode: KeyCodes.b, modifiers: [.control, .option])) == nil)
    }

    @Test func displayString() {
        #expect(Shortcut(keyCode: KeyCodes.v, modifiers: [.command, .shift]).displayString == "⇧⌘V")
        #expect(Shortcut(keyCode: KeyCodes.c, modifiers: [.command], doublePress: true).displayString == "⌘C ×2")
        #expect(Shortcut(keyCode: Shortcut.digitsKeyCode).displayString == "1〜9")
    }

    @Test func reverseUsesHoldModifiers() {
        var k = KeyBindings.defaults
        #expect(k.effective(.holdSelectReverse) == Shortcut(keyCode: KeyCodes.up, modifiers: [.command, .shift]))
        k.setHoldModifiers([.control, .option])
        #expect(k[.holdSelect]?.modifiers == [.control, .option])
        #expect(k.effective(.holdSelectReverse)?.modifiers == [.control, .option])
        // ⌃⌥↑ をほかの操作に割り当てると、逆向きの操作と重なる
        #expect(k.conflicts(assigning: Shortcut(keyCode: KeyCodes.up, modifiers: [.control, .option]), to: .openSnippets) == [.holdSelectReverse])
        // 逆向きのキーを記録するとき、修飾キーは押したまま選ぶ操作のものに合わせて判定する
        #expect(k.conflicts(assigning: Shortcut(keyCode: KeyCodes.v, modifiers: []), to: .holdSelectReverse) == [.holdSelect])
    }

    @Test func kindFilterKeys() {
        var keys = KindFilterKeys()
        #expect(keys.kind(for: KeyCodes.x) == .some(.text))
        #expect(keys.kind(for: KeyCodes.a) == .some(nil))
        #expect(keys.kind(for: KeyCodes.z) == nil)
        #expect(!keys.hasDuplicates)
        keys.set(KeyCodes.x, for: .image)
        #expect(keys.hasDuplicates)
    }
}
