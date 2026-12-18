import Foundation

/// 設定（AppSettings）とは別に、この Mac のアプリが覚えておく小さな記録。
/// 「一度だけ出す知らせを出したか」「ヒントを何回出したか」など。設定の書き出しには含めない。
/// 名前（キー）を変えると今までの記録が消えるので、変えないこと。
public struct LocalRecords {
    public enum Flag: String, CaseIterable, Sendable {
        /// 押したまま選ぶ操作が止まっている理由を、パネルを開いたときに知らせた
        case didExplainInputMonitoring
        /// アクセシビリティの許可が要る理由を、起動したときに知らせた
        case didExplainAccessibility
        /// 学習済みモデルが入っていないことを知らせた
        case didNoteMissingFormulaModel
        /// パネルの上の、入力監視の許可を求める帯を「今後出さない」にした
        case hideInputMonitoringBanner
    }

    public enum Counter: String, CaseIterable, Sendable {
        /// Word と PowerPoint で数式にする手順を出した回数
        case officeFormulaHintCount
    }

    public enum Text: String, CaseIterable, Sendable {
        /// パネルを前回開いていた位置（NSStringFromPoint の形）
        case panelLastOrigin
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - 印

    public func isSet(_ flag: Flag) -> Bool { defaults.bool(forKey: flag.rawValue) }

    public func set(_ flag: Flag, _ value: Bool = true) { defaults.set(value, forKey: flag.rawValue) }

    /// 初めてなら印を付けて true を返す。2回目からは false。一度だけ行うことに使う。
    public func firstTime(_ flag: Flag) -> Bool {
        guard !isSet(flag) else { return false }
        set(flag)
        return true
    }

    // MARK: - 回数

    public func count(_ counter: Counter) -> Int { defaults.integer(forKey: counter.rawValue) }

    /// 上限に達していなければ1つ増やして true を返す。達していれば何もせず false。
    public func incrementIfBelow(_ counter: Counter, limit: Int) -> Bool {
        let n = count(counter)
        guard n < limit else { return false }
        defaults.set(n + 1, forKey: counter.rawValue)
        return true
    }

    // MARK: - 文字

    public func string(_ key: Text) -> String? { defaults.string(forKey: key.rawValue) }

    public func set(_ key: Text, _ value: String?) { defaults.set(value, forKey: key.rawValue) }

    // MARK: - 日ごとの回数

    /// Gemini を使った回数のように、日ごとに数える。日の区切りは `timeZone` で決める
    /// （Gemini の無料枠は太平洋時間の 0 時に戻るので、その時間帯で数える）。
    public func dailyCount(_ prefix: String, on date: Date = Date(), timeZone: TimeZone) -> Int {
        defaults.integer(forKey: Self.dailyKey(prefix, date: date, timeZone: timeZone))
    }

    public func incrementDaily(_ prefix: String, on date: Date = Date(), timeZone: TimeZone) {
        let key = Self.dailyKey(prefix, date: date, timeZone: timeZone)
        defaults.set(defaults.integer(forKey: key) + 1, forKey: key)
    }

    static func dailyKey(_ prefix: String, date: Date, timeZone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = timeZone
        return prefix + "-" + f.string(from: date)
    }
}
