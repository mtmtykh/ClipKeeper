import Foundation

/// 「押したまま選んで貼る」の判定。キーの出来事を受け取り、するべきことを返す。
/// 修飾キーを押したまま進めるキーを押すたびに1つ下へ進み、修飾キーを離した瞬間に貼る。
/// 1回だけ押して離したときは、パネルを開いたままにする。
public struct HoldSelectMachine: Equatable, Sendable {
    public enum Command: Equatable, Sendable {
        /// パネルを開き、先頭を選ぶ。
        case open
        /// 選ぶ位置を動かす。
        case move(Int)
        /// 選んでいる項目を貼る。
        case paste
        /// 何もせずに閉じる。
        case cancel
        /// 押したままの操作を終え、パネルは開いたまま残す。
        case keepOpen
        /// その形で、選んでいる項目をすぐ貼る。
        case pasteAs(ActionID)
    }

    public struct Output: Equatable, Sendable {
        /// このキーの出来事をほかのアプリへ渡さない。
        public var swallow: Bool
        public var command: Command?
    }

    public var holdModifiers: Modifiers
    public var advanceKey: Int
    public var reverseKey: Int?
    /// 修飾キーに ⇧ が入っているとき、左右の ⇧ を両方押しながら進めるキーを押すと1つ上へ戻る。
    public var bothShiftsReverse: Bool
    /// 押したまま選ぶ途中で押すと、その形ですぐ貼るキー（キーの番号 → 貼り方）。
    /// 例: ⌘⇧ を押したまま V で進み、L を押すとその場で Markdown のリンクとして貼る。
    public var actionKeys: [Int: ActionID] = [:]
    /// 離したとき、選んでいる項目をいつも貼る（1 回だけ押して離したときも 1 つ目を貼る）。
    /// false なら、1 回だけ押して離したときはパネルを開いたままにする（前の動き）。
    public var releasePastesSelection = false
    /// 押したまま選ぶ途中で押すと、貼らずにパネルを開いたまま残すキー（初期値は Space）。
    public var keepOpenKey: Int?
    public private(set) var isActive = false
    public private(set) var presses = 0

    public init(holdModifiers: Modifiers, advanceKey: Int, reverseKey: Int?, bothShiftsReverse: Bool = true) {
        self.holdModifiers = holdModifiers
        self.advanceKey = advanceKey
        self.reverseKey = reverseKey
        self.bothShiftsReverse = bothShiftsReverse
    }

    static let pass = Output(swallow: false, command: nil)

    /// キーを押した。`panelVisible` は押す前からパネルが開いていたか。
    /// `bothShifts` は左右の ⇧ を両方押しているか。
    public mutating func keyDown(_ keyCode: Int, modifiers: Modifiers, panelVisible: Bool, bothShifts: Bool = false) -> Output {
        let reverse = bothShifts && bothShiftsReverse && holdModifiers.contains(.shift)
        guard !holdModifiers.isEmpty else { return Self.pass }
        if !isActive {
            guard keyCode == advanceKey, modifiers == holdModifiers else { return Self.pass }
            isActive = true
            if panelVisible {
                // すでに開いていれば、押すたびに1つ下へ進む操作として続ける。
                presses = 2
                return Output(swallow: true, command: .move(reverse ? -1 : 1))
            }
            presses = 1
            return Output(swallow: true, command: .open)
        }
        // 押したままの途中
        if keyCode == KeyCodes.escape {
            reset()
            return Output(swallow: true, command: .cancel)
        }
        guard modifiers == holdModifiers else { return Self.pass }
        if keyCode == advanceKey || keyCode == KeyCodes.down {
            presses += 1
            return Output(swallow: true, command: .move(reverse && keyCode == advanceKey ? -1 : 1))
        }
        if keyCode == reverseKey {
            presses += 1
            return Output(swallow: true, command: .move(-1))
        }
        if let keepOpenKey, keyCode == keepOpenKey {
            // 貼らずに、検索や見比べのためにパネルを開いたまま残す
            reset()
            return Output(swallow: true, command: .keepOpen)
        }
        if let action = actionKeys[keyCode], keyCode != KeyCodes.up {
            // その場で貼って、押したままの操作を終える（このあと修飾キーを離しても、もう一度は貼らない）
            reset()
            return Output(swallow: true, command: .pasteAs(action))
        }
        return Self.pass
    }

    /// 修飾キーが変わった。
    public mutating func flagsChanged(_ modifiers: Modifiers) -> Output {
        guard isActive, !modifiers.isSuperset(of: holdModifiers) else { return Self.pass }
        let pressed = presses
        reset()
        return Output(swallow: false, command: pressed >= 2 || releasePastesSelection ? .paste : .keepOpen)
    }

    /// パネルが外から閉じられたときなどに呼ぶ。
    public mutating func reset() {
        isActive = false
        presses = 0
    }
}
