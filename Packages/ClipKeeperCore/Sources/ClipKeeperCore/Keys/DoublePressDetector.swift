import Foundation

/// 同じキーを決めた間隔のうちに2回押したかを見分ける（⌘C の2回押し）。
public struct DoublePressDetector: Equatable, Sendable {
    public var interval: TimeInterval
    private var lastPress: TimeInterval?

    public init(interval: TimeInterval) {
        self.interval = interval
    }

    /// 対象のキーが押された。2回目なら true。押しっぱなしの繰り返しは数えない。
    public mutating func press(at time: TimeInterval, isRepeat: Bool) -> Bool {
        guard !isRepeat else { return false }
        if let last = lastPress, time - last <= interval {
            lastPress = nil
            return true
        }
        lastPress = time
        return false
    }

    /// ほかのキーが押されたら数え直す。
    public mutating func reset() {
        lastPress = nil
    }
}
