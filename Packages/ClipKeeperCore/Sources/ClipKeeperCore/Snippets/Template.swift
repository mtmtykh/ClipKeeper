import Foundation

/// 穴埋めテンプレート。
/// `{{宛名}}` 入力欄、`{{宛名:田中}}` 初期値つきの入力欄、`{{日付:yyyy/MM/dd}}` 今日の日付、
/// `{{時刻:HH:mm}}` 今の時刻、`{{クリップボード}}` 今のクリップボードの中身。
public enum Template {
    public enum Token: Equatable, Sendable {
        case literal(String)
        case field(name: String, defaultValue: String?)
        case date(format: String)
        case time(format: String)
        case clipboard
    }

    public struct Field: Equatable, Sendable {
        public var name: String
        public var defaultValue: String?
    }

    static let dateNames: Set<String> = ["日付", "date", "Date"]
    static let timeNames: Set<String> = ["時刻", "time", "Time"]
    static let clipboardNames: Set<String> = ["クリップボード", "clipboard", "Clipboard"]
    public static let defaultDateFormat = "yyyy/MM/dd"
    public static let defaultTimeFormat = "HH:mm"

    public static func parse(_ text: String) -> [Token] {
        var tokens: [Token] = []
        var rest = Substring(text)
        var literal = ""
        while let open = rest.range(of: "{{") {
            guard let close = rest[open.upperBound...].range(of: "}}") else { break }
            let inner = rest[open.upperBound..<close.lowerBound]
            literal += rest[..<open.lowerBound]
            if inner.isEmpty || inner.contains("{") || inner.contains("\n") {
                // 記法ではないので、そのまま文字として残す。
                literal += rest[open.lowerBound..<close.upperBound]
            } else {
                if !literal.isEmpty { tokens.append(.literal(literal)); literal = "" }
                tokens.append(token(for: String(inner)))
            }
            rest = rest[close.upperBound...]
        }
        literal += rest
        if !literal.isEmpty { tokens.append(.literal(literal)) }
        return tokens
    }

    static func token(for inner: String) -> Token {
        let parts = inner.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let name = parts[0].trimmingCharacters(in: .whitespaces)
        let arg = parts.count > 1 ? String(parts[1]) : nil
        if dateNames.contains(name) { return .date(format: arg.flatMap { $0.isEmpty ? nil : $0 } ?? defaultDateFormat) }
        if timeNames.contains(name) { return .time(format: arg.flatMap { $0.isEmpty ? nil : $0 } ?? defaultTimeFormat) }
        if clipboardNames.contains(name) { return .clipboard }
        return .field(name: name, defaultValue: arg)
    }

    /// 入力欄の一覧（同じ名前は1つにまとめ、最初に出た順）。
    public static func fields(in text: String) -> [Field] {
        var seen = Set<String>()
        var result: [Field] = []
        for case let .field(name, defaultValue) in parse(text) where !seen.contains(name) {
            seen.insert(name)
            result.append(Field(name: name, defaultValue: defaultValue))
        }
        return result
    }

    /// 記法を含むか。
    public static func isTemplate(_ text: String) -> Bool {
        parse(text).contains { if case .literal = $0 { return false } else { return true } }
    }

    public static func render(_ text: String, values: [String: String], now: Date = Date(), clipboard: String? = nil,
                              locale: Locale = Locale(identifier: "ja_JP"), timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.calendar = Calendar(identifier: .gregorian)
        return parse(text).map { token -> String in
            switch token {
            case .literal(let s): return s
            case .field(let name, let def): return values[name] ?? def ?? ""
            case .date(let format), .time(let format):
                formatter.dateFormat = format
                return formatter.string(from: now)
            case .clipboard: return clipboard ?? ""
            }
        }.joined()
    }
}
