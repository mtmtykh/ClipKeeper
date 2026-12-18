import Foundation
import Testing
@testable import ClipKeeperCore

@Suite struct ModifierTapTests {
    @Test func doubleTapOptionFiresOnSecondPress() {
        var d = ModifierTapDetector(interval: 0.35)
        #expect(d.flagsChanged([.option], at: 0.00) == nil)
        #expect(d.flagsChanged([], at: 0.08) == nil)
        #expect(d.flagsChanged([.option], at: 0.20) == .option)
        // 2回目を離しても、何も起きない。続けてもう一度押しても、3回目としては数えない
        #expect(d.flagsChanged([], at: 0.28) == nil)
        #expect(d.flagsChanged([.option], at: 0.35) == nil)
    }

    @Test func slowSecondPressDoesNotFire() {
        var d = ModifierTapDetector(interval: 0.35)
        _ = d.flagsChanged([.option], at: 0)
        _ = d.flagsChanged([], at: 0.1)
        #expect(d.flagsChanged([.option], at: 0.6) == nil)
        // ただし、それを1回目として数え直す
        _ = d.flagsChanged([], at: 0.7)
        #expect(d.flagsChanged([.option], at: 0.8) == .option)
    }

    @Test func longHoldIsNotATap() {
        var d = ModifierTapDetector(interval: 0.35)
        _ = d.flagsChanged([.option], at: 0)
        _ = d.flagsChanged([], at: 0.8)   // 長く押していた
        #expect(d.flagsChanged([.option], at: 0.9) == nil)
    }

    @Test func typingWithOptionCancels() {
        var d = ModifierTapDetector(interval: 0.35)
        _ = d.flagsChanged([.option], at: 0)
        d.keyDown()                        // ⌥ を押しながら文字を打った
        _ = d.flagsChanged([], at: 0.1)
        #expect(d.flagsChanged([.option], at: 0.2) == nil)
    }

    @Test func otherModifierCombinationsCancel() {
        var d = ModifierTapDetector(interval: 0.35)
        _ = d.flagsChanged([.option], at: 0)
        _ = d.flagsChanged([.option, .shift], at: 0.05)
        _ = d.flagsChanged([], at: 0.1)
        #expect(d.flagsChanged([.option], at: 0.2) == nil)
        // ⌘⇧ を一緒に押す（押したまま選ぶ操作）は、2回押しにならない
        var e = ModifierTapDetector(interval: 0.35)
        _ = e.flagsChanged([.command, .shift], at: 0)
        _ = e.flagsChanged([], at: 0.1)
        #expect(e.flagsChanged([.command, .shift], at: 0.2) == nil)
    }

    @Test func differentModifiersDoNotPair() {
        var d = ModifierTapDetector(interval: 0.35)
        _ = d.flagsChanged([.option], at: 0)
        _ = d.flagsChanged([], at: 0.1)
        #expect(d.flagsChanged([.command], at: 0.2) == nil)
    }

    @Test func shortcutDisplayAndConflicts() {
        let s = Shortcut.modifierDoubleTap(.option)
        #expect(s.isModifierDoubleTap)
        #expect(s.displayString == "⌥ ×2")
        #expect(!Shortcut(keyCode: KeyCodes.c, modifiers: [.command], doublePress: true).isModifierDoubleTap)
        // 同じ修飾キーの2回押しどうしは重なる。⌘C ×2 とは重ならない
        #expect(KeyBindings.overlaps(s, .modifierDoubleTap(.option)))
        #expect(!KeyBindings.overlaps(s, .modifierDoubleTap(.command)))
        #expect(!KeyBindings.overlaps(.modifierDoubleTap(.command), Shortcut(keyCode: KeyCodes.c, modifiers: [.command], doublePress: true)))
    }
}
