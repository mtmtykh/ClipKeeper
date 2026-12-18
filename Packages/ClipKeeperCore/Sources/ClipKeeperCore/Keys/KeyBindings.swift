import Foundation

public enum ActionScope: String, Codable, Sendable {
    case global
    case panel
}

/// 割り当てを変えられる操作の一覧。
public enum ActionID: String, Codable, CaseIterable, Sendable {
    // 全体
    case openPanel
    case holdSelect
    /// 押したまま選ぶ操作で、1つ上へ戻る。修飾キーは holdSelect と同じものを使う。
    case holdSelectReverse
    case captureScreenText
    case colorPicker
    case quickEdit
    case toggleTemporaryMode
    case openSnippets
    /// 画面の範囲を選び、数式として読む。
    case captureFormula
    // パネル
    case paste
    case pastePlain
    case pin
    case edit
    case openURL
    case filterKind
    case expand
    case deleteItem
    case saveSnippet
    case pasteNth
    case nextTab
    case previousTab
    case nextFolder
    case previousFolder
    // 研究向け（パネル）: 変換して貼る
    case pasteLaTeX
    case pasteUnicode
    case pasteBibTeX
    case pastePDFRepaired
    case pasteRaw
    case pastePunctuation
    case pasteUnits
    case pasteCite
    // v2（パネル）
    case pasteMarkdownLink
    case pasteImageText
    case pasteBibFromDOI

    public var scope: ActionScope {
        switch self {
        case .openPanel, .holdSelect, .holdSelectReverse, .captureScreenText, .colorPicker, .quickEdit, .toggleTemporaryMode, .openSnippets,
             .captureFormula:
            return .global
        default:
            return .panel
        }
    }

    public var defaultShortcut: Shortcut? {
        switch self {
        case .openPanel: return Shortcut(keyCode: KeyCodes.v, modifiers: [.command, .shift])
        case .holdSelect: return Shortcut(keyCode: KeyCodes.v, modifiers: [.command, .shift])
        case .holdSelectReverse: return Shortcut(keyCode: KeyCodes.up, modifiers: [.command, .shift])
        case .captureScreenText: return Shortcut(keyCode: KeyCodes.s, modifiers: [.control, .command])
        case .colorPicker: return Shortcut(keyCode: KeyCodes.c, modifiers: [.control, .command])
        case .quickEdit: return Shortcut(keyCode: KeyCodes.c, modifiers: [.command], doublePress: true)
        case .toggleTemporaryMode, .openSnippets, .captureFormula: return nil
        case .paste: return Shortcut(keyCode: KeyCodes.returnKey)
        case .pastePlain: return Shortcut(keyCode: KeyCodes.returnKey, modifiers: [.option])
        case .pin: return Shortcut(keyCode: KeyCodes.p, modifiers: [.command])
        case .edit: return Shortcut(keyCode: KeyCodes.e, modifiers: [.command])
        case .openURL: return Shortcut(keyCode: KeyCodes.r, modifiers: [.command])
        case .filterKind: return Shortcut(keyCode: KeyCodes.t, modifiers: [.command])
        case .expand: return Shortcut(keyCode: KeyCodes.space)
        case .deleteItem: return Shortcut(keyCode: KeyCodes.delete, modifiers: [.command])
        case .saveSnippet: return Shortcut(keyCode: KeyCodes.s, modifiers: [.command])
        case .pasteNth: return Shortcut(keyCode: Shortcut.digitsKeyCode, modifiers: [.command])
        case .nextTab: return Shortcut(keyCode: KeyCodes.tab)
        case .previousTab: return Shortcut(keyCode: KeyCodes.tab, modifiers: [.shift])
        case .nextFolder: return Shortcut(keyCode: KeyCodes.rightBracket, modifiers: [.command])
        case .previousFolder: return Shortcut(keyCode: KeyCodes.leftBracket, modifiers: [.command])
        case .pasteLaTeX: return Shortcut(keyCode: KeyCodes.j, modifiers: [.control])
        case .pasteUnicode: return Shortcut(keyCode: KeyCodes.u, modifiers: [.control])
        case .pasteBibTeX: return Shortcut(keyCode: KeyCodes.b, modifiers: [.control])
        case .pastePDFRepaired: return Shortcut(keyCode: KeyCodes.f, modifiers: [.control])
        case .pasteRaw: return Shortcut(keyCode: KeyCodes.r, modifiers: [.control])
        case .pastePunctuation: return Shortcut(keyCode: KeyCodes.comma, modifiers: [.control])
        case .pasteUnits: return Shortcut(keyCode: KeyCodes.m, modifiers: [.control])
        case .pasteCite: return Shortcut(keyCode: KeyCodes.c, modifiers: [.control])
        case .pasteMarkdownLink: return Shortcut(keyCode: KeyCodes.l, modifiers: [.control])
        case .pasteImageText: return Shortcut(keyCode: KeyCodes.o, modifiers: [.control])
        case .pasteBibFromDOI: return Shortcut(keyCode: KeyCodes.k, modifiers: [.control])
        }
    }

    /// 2つの操作が同じキーを共有してよい組み合わせ。
    /// 「パネルを開く」と「押したまま選んで貼る」は、軽く押すか押し続けるかで見分ける。
    static let sharablePairs: Set<Set<ActionID>> = [[.openPanel, .holdSelect]]
}

/// 2つの操作の割り当ての重なり。
public struct KeyConflict: Equatable, Sendable {
    public var first: ActionID
    public var second: ActionID
}

/// macOS やほかのアプリがよく使うキー。
public enum CommonKeyUse: Equatable, Sendable {
    case screenshot
    case spotlight
    case inputSource
    case appSwitcher
    case standardEdit
    case appCommand
    case pasteAndMatchStyle
    case forceQuit
    case lockScreen
}

/// 「操作の名前 → キー」の表。キーを処理するところはすべてこれを見る。
public struct KeyBindings: Codable, Equatable, Sendable {
    /// 値が nil のときは「割り当てなし」。表にない操作は初期値を使う。
    public var map: [String: Shortcut?]

    public init(map: [String: Shortcut?]) { self.map = map }

    public static var defaults: KeyBindings {
        var map: [String: Shortcut?] = [:]
        for action in ActionID.allCases { map[action.rawValue] = .some(action.defaultShortcut) }
        return KeyBindings(map: map)
    }

    public subscript(action: ActionID) -> Shortcut? {
        get {
            if let value = map[action.rawValue] { return value }
            return action.defaultShortcut
        }
        set { map[action.rawValue] = .some(newValue) }
    }

    /// 実際に効くキー。逆向きの操作は、押したまま選ぶ操作の修飾キーを使う。
    public func effective(_ action: ActionID) -> Shortcut? {
        guard var s = self[action] else { return nil }
        if action == .holdSelectReverse {
            guard let hold = self[.holdSelect] else { return nil }
            s.modifiers = hold.modifiers
        }
        return s
    }

    /// 押したまま選ぶ操作の修飾キーを変える（逆向きの操作も合わせる）。
    public mutating func setHoldModifiers(_ modifiers: Modifiers) {
        if var hold = self[.holdSelect] { hold.modifiers = modifiers; self[.holdSelect] = hold }
        if var reverse = self[.holdSelectReverse] { reverse.modifiers = modifiers; self[.holdSelectReverse] = reverse }
    }

    // nil を null として必ず書き出す（「割り当てなし」と「未設定」を区別するため）。
    struct DynamicKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public init(from decoder: Decoder) throws {
        let outer = try decoder.container(keyedBy: DynamicKey.self)
        let c = try outer.nestedContainer(keyedBy: DynamicKey.self, forKey: DynamicKey(stringValue: "map"))
        var map: [String: Shortcut?] = [:]
        for key in c.allKeys {
            if try c.decodeNil(forKey: key) {
                map[key.stringValue] = .some(nil)
            } else {
                map[key.stringValue] = try c.decode(Shortcut.self, forKey: key)
            }
        }
        self.map = map
    }

    public func encode(to encoder: Encoder) throws {
        var outer = encoder.container(keyedBy: DynamicKey.self)
        var c = outer.nestedContainer(keyedBy: DynamicKey.self, forKey: DynamicKey(stringValue: "map"))
        for key in map.keys.sorted() {
            switch map[key]! {
            case .some(let value): try c.encode(value, forKey: DynamicKey(stringValue: key))
            case .none: try c.encodeNil(forKey: DynamicKey(stringValue: key))
            }
        }
    }

    // MARK: - スニペットのフォルダを開くキー

    /// フォルダを開くキーも、この表に「snippetFolder:フォルダの uuid」の名前で入れる。初期値はなし。
    public static let snippetFolderPrefix = "snippetFolder:"

    public func snippetFolderShortcut(uuid: String) -> Shortcut? {
        map[Self.snippetFolderPrefix + uuid] ?? nil
    }

    /// nil なら割り当てを外す（表から消す）。
    public mutating func setSnippetFolderShortcut(_ shortcut: Shortcut?, uuid: String) {
        if let shortcut { map[Self.snippetFolderPrefix + uuid] = .some(shortcut) } else { map[Self.snippetFolderPrefix + uuid] = nil }
    }

    /// 割り当てのあるフォルダ（uuid の順）。
    public var snippetFolderShortcuts: [(uuid: String, shortcut: Shortcut)] {
        map.keys.sorted().compactMap { key in
            guard key.hasPrefix(Self.snippetFolderPrefix), let s = map[key] ?? nil else { return nil }
            return (String(key.dropFirst(Self.snippetFolderPrefix.count)), s)
        }
    }

    /// フォルダに `shortcut` を割り当てたときに重なる、全体で効く操作とほかのフォルダ。
    public func conflicts(assigningFolder shortcut: Shortcut, uuid: String) -> (actions: [ActionID], folders: [String]) {
        let actions = ActionID.allCases.filter { a in
            guard a.scope == .global, let existing = effective(a) else { return false }
            return Self.overlaps(existing, shortcut)
        }
        let folders = snippetFolderShortcuts.filter { $0.uuid != uuid && Self.overlaps($0.shortcut, shortcut) }.map(\.uuid)
        return (actions, folders)
    }

    // MARK: - 重なりの判定

    /// 2つの割り当てが同じキー操作になるか。
    public static func overlaps(_ x: Shortcut, _ y: Shortcut) -> Bool {
        guard x.modifiers == y.modifiers, x.doublePress == y.doublePress else { return false }
        switch (x.isDigits, y.isDigits) {
        case (true, true): return true
        case (true, false): return KeyCodes.digits[y.keyCode] != nil
        case (false, true): return KeyCodes.digits[x.keyCode] != nil
        case (false, false): return x.keyCode == y.keyCode
        }
    }

    /// 表の中のすべての重なり。
    public func conflicts() -> [KeyConflict] {
        var result: [KeyConflict] = []
        let actions = ActionID.allCases
        for (i, a) in actions.enumerated() {
            guard let sa = effective(a) else { continue }
            for b in actions[(i + 1)...] {
                guard let sb = effective(b), !ActionID.sharablePairs.contains([a, b]) else { continue }
                if Self.overlaps(sa, sb) { result.append(KeyConflict(first: a, second: b)) }
            }
        }
        return result
    }

    /// 全体で効く操作に `shortcut` を割り当てたとき、重なるスニペットのフォルダ（uuid）。
    public func folderConflicts(assigning shortcut: Shortcut, to action: ActionID) -> [String] {
        guard action.scope == .global else { return [] }
        var trial = self
        trial[action] = shortcut
        guard let assigned = trial.effective(action) else { return [] }
        return snippetFolderShortcuts.filter { Self.overlaps($0.shortcut, assigned) }.map(\.uuid)
    }

    /// `action` に `shortcut` を割り当てたときに重なるほかの操作。
    public func conflicts(assigning shortcut: Shortcut, to action: ActionID) -> [ActionID] {
        var trial = self
        trial[action] = shortcut
        guard let assigned = trial.effective(action) else { return [] }
        return ActionID.allCases.filter { other in
            guard other != action, let existing = trial.effective(other),
                  !ActionID.sharablePairs.contains([action, other]) else { return false }
            return Self.overlaps(existing, assigned)
        }
    }

    /// パネルの中で押されたキーに当たる操作。数字キーは何番目かも返す。
    public func panelAction(keyCode: Int, modifiers: Modifiers) -> (action: ActionID, index: Int?)? {
        for action in ActionID.allCases where action.scope == .panel {
            guard let s = self[action], !s.doublePress, s.modifiers == modifiers else { continue }
            if s.isDigits {
                if let n = KeyCodes.digits[keyCode] { return (action, n) }
            } else if s.keyCode == keyCode || (s.keyCode == KeyCodes.returnKey && keyCode == KeyCodes.keypadEnter) {
                return (action, nil)
            }
        }
        return nil
    }

    // MARK: - よく使われるキーの注意

    public static func commonUse(of s: Shortcut) -> CommonKeyUse? {
        let m = s.modifiers
        let k = s.keyCode
        if m == [.command, .shift], [20, 21, 23, 22].contains(k) { return .screenshot }      // ⌘⇧3〜6
        if m == [.command, .shift], k == KeyCodes.v { return .pasteAndMatchStyle }
        if m == [.command, .option, .shift], k == KeyCodes.v { return .pasteAndMatchStyle }
        if m == [.command], k == KeyCodes.space { return .spotlight }
        if m == [.control], k == KeyCodes.space { return .inputSource }
        if m == [.control, .option], k == KeyCodes.space { return .inputSource }
        if m == [.command], k == KeyCodes.tab { return .appSwitcher }
        if m == [.command], [KeyCodes.c, KeyCodes.v, KeyCodes.x, KeyCodes.z, KeyCodes.a].contains(k) { return .standardEdit }
        if m == [.command], [KeyCodes.q, KeyCodes.w, KeyCodes.h, KeyCodes.m, KeyCodes.s, KeyCodes.n, KeyCodes.o, KeyCodes.p, KeyCodes.t, KeyCodes.comma, KeyCodes.f].contains(k) { return .appCommand }
        if m == [.command, .option], k == KeyCodes.escape { return .forceQuit }
        if m == [.control, .command], k == KeyCodes.q { return .lockScreen }
        return nil
    }
}

/// ⌘T のあとに押して種類を選ぶキー。
/// 押したまま選ぶ途中で押すと、その形ですぐ貼るキー（修飾キーは使わない）。
/// 左手で修飾キーを押したまま右手で押せるよう、初期値は右手側のキーにしている。
public struct HoldActionKeys: Codable, Equatable, Sendable {
    public var markdownLink = KeyCodes.l
    public var imageText = KeyCodes.o
    public var bibFromDOI = KeyCodes.k
    public var latex = KeyCodes.j
    public var unicode = KeyCodes.u
    public var plain = KeyCodes.p
    /// 貼らずにパネルを開いたまま残すキー（親指で押せる Space）
    public var keepOpen = KeyCodes.space

    public init() {}

    enum CodingKeys: String, CodingKey { case markdownLink, imageText, bibFromDOI, latex, unicode, plain, keepOpen }

    /// 前の版の設定（keepOpen がない）も読めるよう、ない項目は初期値にする。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = HoldActionKeys()
        markdownLink = try c.decodeIfPresent(Int.self, forKey: .markdownLink) ?? d.markdownLink
        imageText = try c.decodeIfPresent(Int.self, forKey: .imageText) ?? d.imageText
        bibFromDOI = try c.decodeIfPresent(Int.self, forKey: .bibFromDOI) ?? d.bibFromDOI
        latex = try c.decodeIfPresent(Int.self, forKey: .latex) ?? d.latex
        unicode = try c.decodeIfPresent(Int.self, forKey: .unicode) ?? d.unicode
        plain = try c.decodeIfPresent(Int.self, forKey: .plain) ?? d.plain
        keepOpen = try c.decodeIfPresent(Int.self, forKey: .keepOpen) ?? d.keepOpen
    }

    /// すべてのキー（貼り方の 6 つと、開いたままにするキー）。重なりの判定に使う。
    public var allKeyCodes: [Int] { entries.map(\.keyCode) + [keepOpen] }

    public var entries: [(action: ActionID, keyCode: Int)] {
        [(.pasteMarkdownLink, markdownLink), (.pasteImageText, imageText), (.pasteBibFromDOI, bibFromDOI),
         (.pasteLaTeX, latex), (.pasteUnicode, unicode), (.pastePlain, plain)]
    }

    public func action(for keyCode: Int) -> ActionID? {
        entries.first { $0.keyCode == keyCode }?.action
    }

    public mutating func set(_ keyCode: Int, for action: ActionID) {
        switch action {
        case .pasteMarkdownLink: markdownLink = keyCode
        case .pasteImageText: imageText = keyCode
        case .pasteBibFromDOI: bibFromDOI = keyCode
        case .pasteLaTeX: latex = keyCode
        case .pasteUnicode: unicode = keyCode
        case .pastePlain: plain = keyCode
        default: break
        }
    }

    /// 押したまま選ぶ操作の進めるキー、戻るキー、Esc、矢印とは重ねられない。
    public static func isReserved(_ keyCode: Int, advance: Int?, reverse: Int?) -> Bool {
        [advance, reverse, KeyCodes.escape, KeyCodes.up, KeyCodes.down].contains(keyCode)
    }
}

public struct KindFilterKeys: Codable, Equatable, Sendable {
    public var all = KeyCodes.a
    public var text = KeyCodes.x
    public var image = KeyCodes.i
    public var url = KeyCodes.u
    public var color = KeyCodes.c
    public var file = KeyCodes.f

    public init() {}

    /// 押したキーに当たる種類。`.some(nil)` は「全部」。
    public func kind(for keyCode: Int) -> ClipKind?? {
        switch keyCode {
        case all: return .some(nil)
        case text: return .some(.text)
        case image: return .some(.image)
        case url: return .some(.url)
        case color: return .some(.color)
        case file: return .some(.file)
        default: return nil
        }
    }

    public var entries: [(kind: ClipKind?, keyCode: Int)] {
        [(nil, all), (.text, text), (.image, image), (.url, url), (.color, color), (.file, file)]
    }

    public mutating func set(_ keyCode: Int, for kind: ClipKind?) {
        switch kind {
        case nil: all = keyCode
        case .text?: text = keyCode
        case .image?: image = keyCode
        case .url?: url = keyCode
        case .color?: color = keyCode
        case .file?: file = keyCode
        }
    }

    /// 同じキーが2つ以上の種類に割り当てられているか。
    public var hasDuplicates: Bool {
        let codes = entries.map(\.keyCode)
        return Set(codes).count != codes.count
    }
}
