import Foundation

/// 修飾キーだけを2回すばやく押したこと（⌥ を2回 など）を見分ける。
/// 1回目は「押してすぐ離す」、2回目は押した瞬間に見分ける（離すのを待たない）。
/// 間にほかのキーを押したり、ほかの修飾キーと一緒に押したりしたら数え直す。左右は区別しない。
public struct ModifierTapDetector: Equatable, Sendable {
    /// 1回目を押してから離すまで、離してから2回目を押すまでの、それぞれの長さの上限。
    public var interval: TimeInterval

    private struct Press: Equatable, Sendable {
        var modifiers: Modifiers
        var time: TimeInterval
    }
    /// 修飾キーを1つだけ押している最中。
    private var down: Press?
    /// 修飾キーを1つだけ押してすぐ離した（1回目）。
    private var tapped: Press?

    public init(interval: TimeInterval = 0.35) {
        self.interval = interval
    }

    /// 修飾キーの状態が変わった。2回目を押した瞬間なら、その修飾キーを返す。
    public mutating func flagsChanged(_ modifiers: Modifiers, at time: TimeInterval) -> Modifiers? {
        if modifiers.isEmpty {
            // 離した。押してすぐ離したなら、1回目として覚える
            if let d = down, time - d.time <= interval {
                tapped = Press(modifiers: d.modifiers, time: time)
            } else {
                tapped = nil
            }
            down = nil
            return nil
        }
        guard Self.isSingle(modifiers), down == nil else {
            // 2つ以上の修飾キーを一緒に押した、または押したまま別の修飾キーを足した
            down = nil
            tapped = nil
            return nil
        }
        if let t = tapped, t.modifiers == modifiers, time - t.time <= interval {
            // 2回目。離したときに次の1回目と数えないよう、押している最中としては覚えない
            tapped = nil
            down = nil
            return modifiers
        }
        tapped = nil
        down = Press(modifiers: modifiers, time: time)
        return nil
    }

    /// 修飾キー以外のキーが押された（⌥ を押しながら文字を打ったなど）。
    public mutating func keyDown() {
        down = nil
        tapped = nil
    }

    static func isSingle(_ m: Modifiers) -> Bool {
        [Modifiers.command, .shift, .option, .control].filter { m.contains($0) }.count == 1
    }
}
