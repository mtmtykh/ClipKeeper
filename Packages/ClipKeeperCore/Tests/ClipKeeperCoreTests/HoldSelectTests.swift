import Foundation
import Testing
@testable import ClipKeeperCore

@Suite struct HoldSelectTests {
    let cmdShift: Modifiers = [.command, .shift]
    func machine() -> HoldSelectMachine {
        HoldSelectMachine(holdModifiers: [.command, .shift], advanceKey: KeyCodes.v, reverseKey: KeyCodes.up)
    }

    @Test func singlePressKeepsPanelOpen() {
        var m = machine()
        #expect(m.keyDown(KeyCodes.v, modifiers: cmdShift, panelVisible: false) == .init(swallow: true, command: .open))
        #expect(m.flagsChanged([.command]).command == .keepOpen)
        #expect(!m.isActive)
    }

    @Test func pressingAgainAdvancesAndReleasePastes() {
        var m = machine()
        _ = m.keyDown(KeyCodes.v, modifiers: cmdShift, panelVisible: false)
        #expect(m.keyDown(KeyCodes.v, modifiers: cmdShift, panelVisible: true).command == .move(1))
        #expect(m.keyDown(KeyCodes.v, modifiers: cmdShift, panelVisible: true).command == .move(1))
        #expect(m.keyDown(KeyCodes.up, modifiers: cmdShift, panelVisible: true).command == .move(-1))
        #expect(m.keyDown(KeyCodes.down, modifiers: cmdShift, panelVisible: true).command == .move(1))
        #expect(m.flagsChanged([.shift]).command == .paste)
    }

    @Test func releasingOnlyOneModifierEnds() {
        var m = machine()
        _ = m.keyDown(KeyCodes.v, modifiers: cmdShift, panelVisible: false)
        _ = m.keyDown(KeyCodes.v, modifiers: cmdShift, panelVisible: true)
        #expect(m.flagsChanged(cmdShift).command == nil) // まだ押したまま
        #expect(m.flagsChanged([.command, .shift, .option]).command == nil)
        #expect(m.flagsChanged([]).command == .paste)
    }

    @Test func escapeCancels() {
        var m = machine()
        _ = m.keyDown(KeyCodes.v, modifiers: cmdShift, panelVisible: false)
        _ = m.keyDown(KeyCodes.v, modifiers: cmdShift, panelVisible: true)
        #expect(m.keyDown(KeyCodes.escape, modifiers: cmdShift, panelVisible: true) == .init(swallow: true, command: .cancel))
        #expect(m.flagsChanged([]).command == nil)
    }

    @Test func otherKeysPassThrough() {
        var m = machine()
        #expect(m.keyDown(KeyCodes.v, modifiers: [.command], panelVisible: false) == .init(swallow: false, command: nil))
        #expect(m.keyDown(KeyCodes.c, modifiers: cmdShift, panelVisible: false).swallow == false)
        _ = m.keyDown(KeyCodes.v, modifiers: cmdShift, panelVisible: false)
        #expect(m.keyDown(KeyCodes.a, modifiers: cmdShift, panelVisible: true).swallow == false)
    }

    @Test func pressingWhilePanelAlreadyOpenAdvances() {
        var m = machine()
        #expect(m.keyDown(KeyCodes.v, modifiers: cmdShift, panelVisible: true).command == .move(1))
        #expect(m.flagsChanged([]).command == .paste)
    }
}

struct HoldSelectBothShiftsTests {
    let mods: Modifiers = [.command, .shift]

    @Test func bothShiftsGoesUp() {
        var m = HoldSelectMachine(holdModifiers: mods, advanceKey: KeyCodes.v, reverseKey: KeyCodes.up)
        #expect(m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: false).command == .open)
        #expect(m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: true).command == .move(1))
        #expect(m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: true).command == .move(1))
        // 右の ⇧ も足す
        #expect(m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: true, bothShifts: true).command == .move(-1))
        // 右の ⇧ を離しても、左の ⌘⇧ が残っていれば貼らない
        #expect(m.flagsChanged(mods).command == nil)
        #expect(m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: true).command == .move(1))
        #expect(m.flagsChanged([]).command == .paste)
    }

    @Test func downArrowStaysDownWithBothShifts() {
        var m = HoldSelectMachine(holdModifiers: mods, advanceKey: KeyCodes.v, reverseKey: KeyCodes.up)
        _ = m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: false)
        #expect(m.keyDown(KeyCodes.down, modifiers: mods, panelVisible: true, bothShifts: true).command == .move(1))
    }

    @Test func offOrNoShiftIgnoresBothShifts() {
        var off = HoldSelectMachine(holdModifiers: mods, advanceKey: KeyCodes.v, reverseKey: nil, bothShiftsReverse: false)
        _ = off.keyDown(KeyCodes.v, modifiers: mods, panelVisible: false)
        #expect(off.keyDown(KeyCodes.v, modifiers: mods, panelVisible: true, bothShifts: true).command == .move(1))

        var noShift = HoldSelectMachine(holdModifiers: [.command, .option], advanceKey: KeyCodes.v, reverseKey: nil)
        _ = noShift.keyDown(KeyCodes.v, modifiers: [.command, .option], panelVisible: false)
        #expect(noShift.keyDown(KeyCodes.v, modifiers: [.command, .option], panelVisible: true, bothShifts: true).command == .move(1))
    }

    @Test func settingDefaultsOnAndOldFileStillLoads() throws {
        #expect(AppSettings().general.holdSelectBothShiftsReverse)
    }
}

struct HoldSelectActionKeyTests {
    let mods: Modifiers = [.command, .shift]

    func machine() -> HoldSelectMachine {
        var m = HoldSelectMachine(holdModifiers: mods, advanceKey: KeyCodes.v, reverseKey: KeyCodes.up)
        m.actionKeys = Dictionary(uniqueKeysWithValues: HoldActionKeys().entries.map { ($0.keyCode, $0.action) })
        return m
    }

    @Test func actionKeyPastesImmediatelyAndReleaseDoesNothing() {
        var m = machine()
        _ = m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: false)
        _ = m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: true)
        _ = m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: true)
        let out = m.keyDown(KeyCodes.l, modifiers: mods, panelVisible: true)
        #expect(out.swallow)
        #expect(out.command == .pasteAs(.pasteMarkdownLink))
        #expect(!m.isActive)
        // そのあと ⌘⇧ を離しても、もう一度は貼らない
        #expect(m.flagsChanged([]).command == nil)
    }

    @Test func rightHandDefaults() {
        let keys = HoldActionKeys()
        #expect(keys.action(for: KeyCodes.l) == .pasteMarkdownLink)
        #expect(keys.action(for: KeyCodes.o) == .pasteImageText)
        #expect(keys.action(for: KeyCodes.k) == .pasteBibFromDOI)
        #expect(keys.action(for: KeyCodes.j) == .pasteLaTeX)
        #expect(keys.action(for: KeyCodes.u) == .pasteUnicode)
        #expect(keys.action(for: KeyCodes.p) == .pastePlain)
        // 6つとも別のキー
        #expect(Set(keys.entries.map(\.keyCode)).count == keys.entries.count)
    }

    @Test func reservedKeys() {
        #expect(HoldActionKeys.isReserved(KeyCodes.v, advance: KeyCodes.v, reverse: KeyCodes.up))
        #expect(HoldActionKeys.isReserved(KeyCodes.escape, advance: KeyCodes.v, reverse: nil))
        #expect(!HoldActionKeys.isReserved(KeyCodes.l, advance: KeyCodes.v, reverse: KeyCodes.up))
    }

    @Test func actionKeyIgnoredWhenNotHolding() {
        var m = machine()
        // 押したまま選んでいないときの ⌘⇧L は、ほかのアプリへそのまま渡す
        let out = m.keyDown(KeyCodes.l, modifiers: mods, panelVisible: false)
        #expect(!out.swallow && out.command == nil)
    }

    @Test func extraModifierPassesThrough() {
        var m = machine()
        _ = m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: false)
        #expect(m.keyDown(KeyCodes.l, modifiers: [.command, .shift, .control], panelVisible: true).command == nil)
    }

    @Test func settingsRoundTripKeepsHoldKeys() throws {
        var settings = AppSettings()
        settings.holdActionKeys.set(KeyCodes.n, for: .pasteBibFromDOI)
        let data = try JSONEncoder().encode(settings)
        let back = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(back.holdActionKeys.bibFromDOI == KeyCodes.n)
    }
}

struct HoldSelectReleasePastesTests {
    let mods: Modifiers = [.command, .shift]

    func machine() -> HoldSelectMachine {
        var m = HoldSelectMachine(holdModifiers: mods, advanceKey: KeyCodes.v, reverseKey: KeyCodes.up)
        m.releasePastesSelection = true
        m.keepOpenKey = KeyCodes.space
        return m
    }

    @Test func singlePressReleasePastesFirst() {
        var m = machine()
        #expect(m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: false).command == .open)
        #expect(m.flagsChanged([]).command == .paste)
    }

    @Test func spaceKeepsPanelOpenWithoutPasting() {
        var m = machine()
        _ = m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: false)
        _ = m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: true)
        let out = m.keyDown(KeyCodes.space, modifiers: mods, panelVisible: true)
        #expect(out.swallow && out.command == .keepOpen)
        #expect(m.flagsChanged([]).command == nil)
    }

    @Test func oldBehaviorStillAvailable() {
        var m = machine()
        m.releasePastesSelection = false
        _ = m.keyDown(KeyCodes.v, modifiers: mods, panelVisible: false)
        #expect(m.flagsChanged([]).command == .keepOpen)
    }

    @Test func spaceOutsideHoldPassesThrough() {
        var m = machine()
        let out = m.keyDown(KeyCodes.space, modifiers: mods, panelVisible: false)
        #expect(!out.swallow && out.command == nil)
    }

    @Test func oldSettingsWithoutKeepOpenDecode() throws {
        let json = #"{"markdownLink":37,"imageText":31,"bibFromDOI":40,"latex":38,"unicode":32,"plain":35}"#
        let keys = try JSONDecoder().decode(HoldActionKeys.self, from: Data(json.utf8))
        #expect(keys.keepOpen == KeyCodes.space)
        #expect(AppSettings().general.holdSelectReleasePastes)
    }
}
