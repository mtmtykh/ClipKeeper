import Foundation

/// パネルの一覧で、まとめて選んだ項目と、押したまま選ぶ途中のクリックを持つ。
/// キーで動かしている今の項目（カーソル）は呼ぶ側が持ち、ここへは引数で渡し、新しい位置を返してもらう。
public struct PanelSelection: Equatable, Sendable {
    /// まとめて選んだ項目（選んだ順）。
    public private(set) var multi: [Int64] = []
    /// ⌘⇧ を押したまま選んでいる途中か。
    public private(set) var holdActive = false
    /// 押したまま選んでいる途中にクリックした項目（クリックした順）。離したときはこれを貼る。
    public private(set) var holdClicks: [Int64] = []
    /// 最後に押したまま選ぶ途中でクリックした時刻。
    private var lastHoldClick: TimeInterval = -.infinity

    /// 押したまま選ぶ途中のクリックのあと、この秒数の間に届くふつうのクリックは無視する。
    /// 一覧の行は、ダブルクリックかを見分けるために、ふつうのクリックを遅れて届けるため。
    public static let lateClickWindow: TimeInterval = 0.6

    public init() {}

    // MARK: - 状態を消す

    /// パネルを開き直したとき。押したまま選ぶ途中かどうかは、見張りが決めるので残す。
    public mutating func clearForOpen() {
        multi = []
        holdClicks = []
    }

    public mutating func clearMulti() {
        multi = []
    }

    /// 一覧に残っている項目だけを残す（読み込み直したあと）。
    public mutating func retain(_ visible: Set<Int64>) {
        multi = multi.filter(visible.contains)
        holdClicks = holdClicks.filter(visible.contains)
    }

    // MARK: - キーで動かす

    /// 一覧 `ids` の中で、今の項目 `current` から `delta` だけ動かし、新しい項目を返す。
    /// `extend` なら（⇧ を押しながら）、通った項目をまとめて選ぶ。戻る向きなら、最後に足したものを外す。
    public mutating func move(from current: Int64?, by delta: Int, in ids: [Int64], extend: Bool) -> Int64? {
        guard !ids.isEmpty else { return current }
        let index = current.flatMap { ids.firstIndex(of: $0) } ?? -1
        let next = ids[min(max(index + delta, 0), ids.count - 1)]
        if extend, let current, next != current {
            if multi.isEmpty { multi = [current] }
            if let i = multi.firstIndex(of: next), i == multi.count - 2 {
                multi.removeLast()
            } else if !multi.contains(next) {
                multi.append(next)
            }
        } else if !extend {
            multi = []
        }
        return next
    }

    // MARK: - クリック

    /// 一覧の行のふつうのクリック。新しい今の項目を返す。
    /// 押したまま選ぶ途中（とその直後）のクリックは `holdClick` で受けるので、ここでは何もしない。
    public mutating func click(_ id: Int64, current: Int64?, modifiers: Modifiers, in ids: [Int64], now: TimeInterval) -> Int64? {
        if suppressesNormalClick(now: now) { return current }
        if modifiers.contains(.command) {
            // 1つずつ選んだり外したりする
            if multi.isEmpty, let current, current != id { multi = [current] }
            if let i = multi.firstIndex(of: id) { multi.remove(at: i) } else { multi.append(id) }
        } else if modifiers.contains(.shift), let current {
            if let a = ids.firstIndex(of: current), let b = ids.firstIndex(of: id) {
                let range = a <= b ? Array(ids[a...b]) : Array(ids[b...a].reversed())
                if multi.isEmpty { multi = range } else { multi += range.filter { !multi.contains($0) } }
            }
        } else {
            multi = []
        }
        return id
    }

    /// 押したまま選ぶ操作が始まった、または終わった。終わったら途中のクリックを消す。
    public mutating func setHold(_ active: Bool) {
        holdActive = active
        if !active { holdClicks = [] }
    }

    /// 押したまま選んでいる途中のクリック。キーで動かしている位置とは別に、クリックした順に集める。
    /// もう一度クリックすると外す。
    public mutating func holdClick(_ id: Int64, now: TimeInterval) {
        guard holdActive else { return }
        lastHoldClick = now
        if let i = holdClicks.firstIndex(of: id) { holdClicks.remove(at: i) } else { holdClicks.append(id) }
    }

    /// ふつうのクリックとダブルクリックを無視するか。
    public func suppressesNormalClick(now: TimeInterval) -> Bool {
        holdActive || now - lastHoldClick < Self.lateClickWindow
    }

    /// 修飾キーを離して押したまま選ぶ操作を終え、貼る項目を返す。
    /// 途中でクリックした項目があれば、今の項目は含めずに、クリックした順に返す。なければ今の項目。
    public mutating func finishHold(current: Int64?) -> [Int64] {
        let clicked = holdClicks
        setHold(false)
        if !clicked.isEmpty { return clicked }
        return current.map { [$0] } ?? []
    }

    // MARK: - 読み取り

    /// 操作の対象（まとめて選んでいればそれ、なければ今の項目）。
    public func targets(current: Int64?) -> [Int64] {
        if !multi.isEmpty { return multi }
        return current.map { [$0] } ?? []
    }

    /// 行に付ける番号（1 から）。押したまま選ぶ途中のクリックを先に見る。
    public func order(of id: Int64) -> Int? {
        if let i = holdClicks.firstIndex(of: id) { return i + 1 }
        guard multi.count > 1, let i = multi.firstIndex(of: id) else { return nil }
        return i + 1
    }

    /// 行を選んだ色にするか。
    public func isMarked(_ id: Int64) -> Bool {
        multi.contains(id) || holdClicks.contains(id)
    }
}
