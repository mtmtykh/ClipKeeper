import Foundation
import Testing
@testable import ClipKeeperCore

@Suite struct PanelSelectionTests {
    let ids: [Int64] = [10, 20, 30, 40, 50]

    // MARK: - 押したまま選ぶ途中のクリック

    @Test func releaseWithoutClicksPastesCurrent() {
        var s = PanelSelection()
        s.setHold(true)
        #expect(s.finishHold(current: 30) == [30])
        #expect(!s.holdActive)
    }

    @Test func clickDuringHoldPastesOnlyClicked() {
        var s = PanelSelection()
        s.setHold(true)
        s.holdClick(40, now: 1)
        // キーで動かしていた 30 は含めない
        #expect(s.order(of: 30) == nil)
        #expect(s.order(of: 40) == 1)
        #expect(s.finishHold(current: 30) == [40])
    }

    @Test func multipleClicksPasteInClickOrder() {
        var s = PanelSelection()
        s.setHold(true)
        s.holdClick(50, now: 1)
        s.holdClick(10, now: 2)
        s.holdClick(30, now: 3)
        #expect(s.order(of: 50) == 1 && s.order(of: 10) == 2 && s.order(of: 30) == 3)
        #expect(s.finishHold(current: 20) == [50, 10, 30])
    }

    @Test func clickingAgainRemovesClick() {
        var s = PanelSelection()
        s.setHold(true)
        s.holdClick(40, now: 1)
        s.holdClick(20, now: 2)
        s.holdClick(40, now: 3)
        #expect(s.finishHold(current: 30) == [20])
    }

    @Test func removingAllClicksFallsBackToCurrent() {
        var s = PanelSelection()
        s.setHold(true)
        s.holdClick(40, now: 1)
        s.holdClick(40, now: 2)
        #expect(s.finishHold(current: 30) == [30])
    }

    @Test func clickOutsideHoldIsIgnoredByHoldClick() {
        var s = PanelSelection()
        s.holdClick(40, now: 1)
        #expect(s.holdClicks.isEmpty)
    }

    @Test func movingWithKeysKeepsClicks() {
        var s = PanelSelection()
        s.setHold(true)
        s.holdClick(50, now: 1)
        let next = s.move(from: 10, by: 1, in: ids, extend: false)
        #expect(next == 20)
        #expect(s.finishHold(current: next) == [50])
    }

    @Test func cancelDropsClicks() {
        var s = PanelSelection()
        s.setHold(true)
        s.holdClick(50, now: 1)
        s.setHold(false)
        #expect(s.holdClicks.isEmpty)
        #expect(s.targets(current: 10) == [10])
    }

    @Test func normalClickIsSuppressedDuringAndRightAfterHold() {
        var s = PanelSelection()
        s.setHold(true)
        s.holdClick(40, now: 100)
        // 押したままの間に遅れて届いたふつうのクリックは、今の項目を変えない
        #expect(s.click(40, current: 10, modifiers: [.command, .shift], in: ids, now: 100.3) == 10)
        #expect(s.multi.isEmpty)
        _ = s.finishHold(current: 10)
        // 離した直後に遅れて届くクリックも無視する
        #expect(s.suppressesNormalClick(now: 100.5))
        #expect(s.click(40, current: 10, modifiers: [], in: ids, now: 100.5) == 10)
        // 時間がたてば、ふつうに選べる
        #expect(!s.suppressesNormalClick(now: 101))
        #expect(s.click(40, current: 10, modifiers: [], in: ids, now: 101) == 40)
    }

    @Test func reloadDropsMissingClicks() {
        var s = PanelSelection()
        s.setHold(true)
        s.holdClick(40, now: 1)
        s.holdClick(50, now: 2)
        s.retain([10, 20, 50])
        #expect(s.finishHold(current: 10) == [50])
    }

    // MARK: - ふつうの選び方（前からの動き）

    @Test func commandClickTogglesAndSeedsCurrent() {
        var s = PanelSelection()
        #expect(s.click(30, current: 10, modifiers: [.command], in: ids, now: 0) == 30)
        #expect(s.multi == [10, 30])
        _ = s.click(10, current: 30, modifiers: [.command], in: ids, now: 0)
        #expect(s.multi == [30])
    }

    @Test func shiftClickSelectsRangeInDirection() {
        var s = PanelSelection()
        _ = s.click(20, current: 40, modifiers: [.shift], in: ids, now: 0)
        #expect(s.multi == [40, 30, 20])
    }

    @Test func plainClickClearsMulti() {
        var s = PanelSelection()
        _ = s.click(30, current: 10, modifiers: [.command], in: ids, now: 0)
        #expect(s.click(50, current: 30, modifiers: [], in: ids, now: 0) == 50)
        #expect(s.multi.isEmpty)
        #expect(s.targets(current: 50) == [50])
    }

    @Test func shiftMoveExtendsAndBackingUpShrinks() {
        var s = PanelSelection()
        var cur: Int64? = 20
        cur = s.move(from: cur, by: 1, in: ids, extend: true)
        cur = s.move(from: cur, by: 1, in: ids, extend: true)
        #expect(s.multi == [20, 30, 40])
        cur = s.move(from: cur, by: -1, in: ids, extend: true)
        #expect(cur == 30)
        #expect(s.multi == [20, 30])
        _ = s.move(from: cur, by: 1, in: ids, extend: false)
        #expect(s.multi.isEmpty)
    }

    @Test func moveStopsAtEnds() {
        var s = PanelSelection()
        #expect(s.move(from: 50, by: 1, in: ids, extend: false) == 50)
        #expect(s.move(from: 10, by: -1, in: ids, extend: false) == 10)
        #expect(s.move(from: nil, by: 1, in: ids, extend: false) == 10)
        #expect(s.move(from: 10, by: 1, in: [], extend: false) == 10)
    }

    @Test func orderShownOnlyForTwoOrMoreMulti() {
        var s = PanelSelection()
        _ = s.click(30, current: 30, modifiers: [.command], in: ids, now: 0)
        #expect(s.multi == [30])
        #expect(s.order(of: 30) == nil)
        #expect(s.isMarked(30))
    }
}
