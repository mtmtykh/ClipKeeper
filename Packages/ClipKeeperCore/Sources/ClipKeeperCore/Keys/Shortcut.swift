import Foundation

/// 修飾キー。
public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let command = Modifiers(rawValue: 1 << 0)
    public static let shift = Modifiers(rawValue: 1 << 1)
    public static let option = Modifiers(rawValue: 1 << 2)
    public static let control = Modifiers(rawValue: 1 << 3)

    /// ⌃⌥⇧⌘ の順で記号にする。
    public var symbols: String {
        var s = ""
        if contains(.control) { s += "⌃" }
        if contains(.option) { s += "⌥" }
        if contains(.shift) { s += "⇧" }
        if contains(.command) { s += "⌘" }
        return s
    }
}

/// 1つのキーの割り当て。
public struct Shortcut: Codable, Hashable, Sendable {
    /// 仮想キーコード。`digitsKeyCode` は「1〜9 のどれか」を表す。
    public var keyCode: Int
    public var modifiers: Modifiers
    /// 同じキーを続けて2回押す（⌘C を2回 など）。
    public var doublePress: Bool

    public static let digitsKeyCode = -1
    /// 修飾キーだけ（⌥ を2回 など）。`doublePress` と組にして使う。
    public static let modifierOnlyKeyCode = -2

    /// 修飾キーだけを2回すばやく押す割り当て（⌥ ×2 など）。
    public static func modifierDoubleTap(_ modifiers: Modifiers) -> Shortcut {
        Shortcut(keyCode: modifierOnlyKeyCode, modifiers: modifiers, doublePress: true)
    }

    public init(keyCode: Int, modifiers: Modifiers = [], doublePress: Bool = false) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.doublePress = doublePress
    }

    public var isDigits: Bool { keyCode == Self.digitsKeyCode }
    /// 修飾キーだけの2回押しか（入力監視で見張る。Carbon では登録できない）。
    public var isModifierDoubleTap: Bool { keyCode == Self.modifierOnlyKeyCode && doublePress }

    public var displayString: String {
        let key = isDigits ? "1〜9" : keyCode == Self.modifierOnlyKeyCode ? "" : KeyCodes.name(for: keyCode)
        let base = modifiers.symbols + key
        return doublePress ? base + " ×2" : base
    }

    enum CodingKeys: String, CodingKey { case keyCode, modifiers, doublePress }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        keyCode = try c.decode(Int.self, forKey: .keyCode)
        modifiers = try c.decodeIfPresent(Modifiers.self, forKey: .modifiers) ?? []
        doublePress = try c.decodeIfPresent(Bool.self, forKey: .doublePress) ?? false
    }
}

/// よく使う仮想キーコードと表示名。
public enum KeyCodes {
    public static let a = 0, s = 1, d = 2, f = 3, h = 4, g = 5, z = 6, x = 7, c = 8, v = 9
    public static let b = 11, q = 12, w = 13, e = 14, r = 15, y = 16, t = 17
    public static let o = 31, u = 32, i = 34, p = 35, l = 37, j = 38, k = 40, n = 45, m = 46
    public static let returnKey = 36, tab = 48, space = 49, delete = 51, escape = 53, forwardDelete = 117
    public static let keypadEnter = 76
    public static let left = 123, right = 124, down = 125, up = 126
    public static let home = 115, end = 119, pageUp = 116, pageDown = 121
    public static let comma = 43
    public static let leftBracket = 33, rightBracket = 30

    /// 1〜9 の数字キー（上の段）。
    public static let digits: [Int: Int] = [18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9]
    public static let zero = 29

    static let names: [Int: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
        30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";",
        42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 50: "`", 93: "¥", 94: "_",
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "Esc", 117: "⌦", 76: "⌤",
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "PgUp", 121: "PgDn",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        102: "英数", 104: "かな",
    ]

    public static func name(for keyCode: Int) -> String {
        names[keyCode] ?? "Key\(keyCode)"
    }

    public static let functionKeys: Set<Int> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113]
}
