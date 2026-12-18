import Foundation

/// キー操作の早見表（A4 1枚）を、今の割り当てから HTML で組み立てる。PDF にするのはアプリ側。
/// 2段組みの帯の見出しと、「キー ― 短い名詞」の行で、見てすぐ分かる形にする。
public enum CheatSheet {
    /// `snippetFolders` はフォルダの並び順の (uuid, 名前)。キーを決めたフォルダだけを表に載せる。
    public static func html(settings: AppSettings, snippetFolders: [(uuid: String, name: String)] = [], date: Date = Date()) -> String {
        let b = settings.keyBindings
        var unassigned: [String] = []
        func key(_ action: ActionID, _ label: String) -> (String, String)? {
            guard let s = b[action] else { unassigned.append(label); return nil }
            return (shortcutHTML(s), label)
        }
        func pair(_ a: ActionID, _ c: ActionID, _ label: String) -> (String, String)? {
            let x = b[a].map { kbd($0.displayString) }, y = b[c].map { kbd($0.displayString) }
            let keys = [x, y].compactMap { $0 }
            return keys.isEmpty ? nil : (keys.joined(separator: " "), label)
        }

        var sections: [String] = []

        // 押したまま選んで貼る
        if let hold = b[.holdSelect] {
            let mods = kbd(hold.modifiers.symbols)
            let v = kbd(KeyCodes.name(for: hold.keyCode))
            var up: [String] = []
            if let r = b.effective(.holdSelectReverse) { up.append(kbd(KeyCodes.name(for: r.keyCode))) }
            if settings.general.holdSelectBothShiftsReverse && hold.modifiers.contains(.shift) { up.append(L("両方の") + kbd("⇧") + "＋" + v) }
            var rows: [(String, String)?] = [
                (L("\(mods) 押したまま \(v)"), L("1 つ下へ")),
                (L("\(mods) を離す"), L("選択中の項目を貼り付け")),
            ]
            if !up.isEmpty { rows.append((up.joined(separator: " ／ "), L("1 つ上へ"))) }
            rows.append((kbd("Esc"), L("中止")))
            rows.append((L("押したまま \(kbd(KeyCodes.name(for: settings.holdActionKeys.keepOpen)))"), L("貼らずに開いたまま")))
            if !settings.general.holdSelectReleasePastes { rows.append((L("\(mods)\(v) 1 回"), L("パネルを開いたまま"))) }
            let quick = settings.holdActionKeys.entries.map { (kbd(KeyCodes.name(for: $0.keyCode)), holdTitle($0.action)) }
            let card = section(L("押したまま選んで貼る"), icon: "⇣", color: "#FF9500", rows: rows.compactMap { $0 }, wide: true)
            sections.append(card.replacingOccurrences(of: "</section>", with: subsection(L("途中で押すとすぐ貼る（⌃ なし）"), rows: quick) + "</section>"))
        }

        sections.append(section(L("どこでも"), icon: "◎", color: "#34C759", rows: [
            key(.openPanel, b[.openPanel] == b[.holdSelect] && settings.general.holdSelectReleasePastes
                ? L("パネル表示 → 離すと貼り付け") : L("パネルを開く")),
            key(.captureScreenText, L("画面の文字をコピー")),
            b[.captureScreenText] == nil ? nil : (L("　└ 離すとき"), L("\(kbd("⇧")) 画像 ／ \(kbd("⌥")) 数式")),
            key(.captureFormula, L("画面の数式をコピー")),
            key(.colorPicker, L("色のスポイト")),
            key(.quickEdit, L("すぐ編集")),
            key(.toggleTemporaryMode, L("一時履歴モード")),
            key(.openSnippets, L("スニペットを開く")),
        ].compactMap { $0 }))

        // スニペットのフォルダを開くキー（決めたフォルダだけ）
        let folderRows = snippetFolders.compactMap { f in
            b.snippetFolderShortcut(uuid: f.uuid).map { (shortcutHTML($0), L("フォルダ「\(esc(f.name))」")) }
        }
        if !folderRows.isEmpty {
            sections.append(section(L("スニペットのフォルダを開く"), icon: "❏", color: "#FF9F0A",
                                    rows: folderRows + [(L("一覧で \(kbd("1"))〜\(kbd("9"))"), L("選んで貼り付け"))]))
        }

        sections.append(section(L("パネル: 選択と貼り付け"), icon: "☰", color: "#007AFF", rows: [
            (L("文字入力"), L("検索")),
            ("\(kbd("↑")) \(kbd("↓"))", L("選択（先頭で ↑ → ピン留め）")),
            key(.paste, L("貼り付け")),
            key(.pastePlain, L("書式なしで貼り付け")),
            key(.pasteNth, L("n 番目を貼り付け")),
            ("\(kbd("⇧↑")) \(kbd("⇧↓"))", L("複数選択 → 選んだ順に連結")),
            (L("\(kbd("⌘"))＋クリック"), L("1 件ずつ選択")),
            key(.expand, L("拡大表示")),
            (kbd("Esc"), L("閉じる")),
        ].compactMap { $0 }))

        sections.append(section(L("パネル: 項目の操作"), icon: "✎", color: "#5856D6", rows: [
            key(.pin, L("ピン留め")),
            key(.edit, L("編集")),
            key(.openURL, L("URL を開く")),
            key(.saveSnippet, L("スニペットに登録")),
            key(.deleteItem, L("削除")),
            pair(.nextTab, .previousTab, L("タブの切り替え")),
            pair(.previousFolder, .nextFolder, L("フォルダの切り替え")),
        ].compactMap { $0 }))

        if let f = b[.filterKind] {
            // 6 つの種類は 3 列の格子にして高さを詰める
            let cells = settings.kindFilterKeys.entries.map { "<div>\(kbd(KeyCodes.name(for: $0.keyCode))) \(esc(kindTitle($0.kind)))</div>" }.joined()
            let card = section(L("パネル: 種類で絞り込み"), icon: "⏷", color: "#30B0C7", rows: [(L("\(kbd(f.displayString)) のあと"), L("種類のキー"))])
            sections.append(card.replacingOccurrences(of: "</section>", with: "<div class=\"grid3\">\(cells)</div></section>"))
        }

        sections.append(section(L("研究向け: 変換して貼り付け"), icon: "∑", color: "#AF52DE", rows: [
            key(.pasteMarkdownLink, L("Markdown のリンク")),
            key(.pasteImageText, L("画像の中の文字")),
            key(.pasteBibFromDOI, "DOI・arXiv → BibTeX"),
            key(.pasteLaTeX, L("数式 → LaTeX")),
            key(.pasteUnicode, L("数式 → 記号の文字")),
            key(.pasteCite, "<code>\\cite{key}</code>"),
            key(.pasteBibTeX, L("BibTeX の整形")),
            key(.pastePDFRepaired, L("PDF の改行の修正")),
            key(.pastePunctuation, L("句読点の統一")),
            key(.pasteUnits, L("単位の整形")),
            key(.pasteRaw, L("整形前の原文")),
        ].compactMap { $0 }))

        sections.append(section(L("穴埋めテンプレート"), icon: "⌗", color: "#FF2D55", rows: [
            ("\(kbd("⇥")) ／ \(kbd("⏎"))", L("次の欄 ／ 貼り付け")),
            (L("<code>{{宛名}}</code>"), L("入力欄")),
            (L("<code>{{宛名:田中}}</code>"), L("初期値つきの入力欄")),
            (L("<code>{{日付:yyyy/MM/dd}}</code>"), L("今日の日付")),
            (L("<code>{{時刻:HH:mm}}</code>"), L("現在の時刻")),
            (L("<code>{{クリップボード}}</code>"), L("今のクリップボード")),
        ], wide: true))

        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        let lang = Bundle.main.preferredLocalizations.first ?? "ja"
        let note = unassigned.isEmpty ? "" : L("未割り当て: ") + unassigned.map(esc).joined(separator: L("、")) + "　｜　"

        return """
        <!DOCTYPE html>
        <html lang="\(lang)"><head><meta charset="utf-8"><title>ClipKeeper \(esc(L("キー早見表")))</title>
        <style>\(style)</style></head><body>
        <header>
          <h1>ClipKeeper<span>\(esc(L("キー早見表")))</span></h1>
          <div class="legend">\(esc(L("⌘ コマンド　⇧ シフト　⌥ オプション　⌃ コントロール　⏎ リターン　⇥ タブ　⌫ デリート")))</div>
        </header>
        <main>\(sections.joined())</main>
        <footer><span>\(note)\(esc(L("変更: 設定 → キー操作")))</span><span>\(esc(L("\(df.string(from: date)) 時点の割り当て")))</span></footer>
        </body></html>
        """
    }

    // MARK: - 部品

    /// 画面の言語に合わせた文（アプリの文字列カタログから引く。テストでは日本語のまま）。
    static func L(_ value: String.LocalizationValue) -> String { String(localized: value) }

    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    static func kbd(_ s: String) -> String { "<kbd>\(esc(s))</kbd>" }

    /// 2回押しは「⌘C×2」「⌥×2」のように、キーの枠の外に ×2 を付ける。
    static func shortcutHTML(_ s: Shortcut) -> String {
        guard s.doublePress else { return kbd(s.displayString) }
        let key = s.keyCode == Shortcut.modifierOnlyKeyCode ? "" : KeyCodes.name(for: s.keyCode)
        return kbd(s.modifiers.symbols + key) + "×2"
    }

    static func rows(_ items: [(String, String)], wide: Bool = false) -> String {
        let k = wide ? "k wide" : "k"
        return items.map { "<div class=\"r\"><span class=\"\(k)\">\($0.0)</span><span class=\"d\">\($0.1)</span></div>" }.joined()
    }

    /// 見出しの左に、iOS の設定アプリのような色付きの角丸アイコンを置く。
    static func section(_ title: String, icon: String, color: String, rows items: [(String, String)], wide: Bool = false) -> String {
        "<section><h2><span class=\"i\" style=\"background:\(color)\">\(esc(icon))</span>\(esc(title))</h2>\(rows(items, wide: wide))</section>"
    }

    static func subsection(_ title: String, rows items: [(String, String)]) -> String {
        "<h3>\(esc(title))</h3>\(rows(items))"
    }

    static func holdTitle(_ a: ActionID) -> String {
        switch a {
        case .pasteMarkdownLink: return L("Markdown のリンク")
        case .pasteImageText: return L("画像の中の文字")
        case .pasteBibFromDOI: return "DOI・arXiv → BibTeX"
        case .pasteLaTeX: return L("数式 → LaTeX")
        case .pasteUnicode: return L("数式 → 記号の文字")
        case .pastePlain: return L("書式なし")
        default: return a.rawValue
        }
    }

    static func kindTitle(_ k: ClipKind?) -> String {
        switch k {
        case nil: return L("すべて")
        case .text?: return L("テキスト")
        case .image?: return L("画像")
        case .url?: return "URL"
        case .color?: return L("色")
        case .file?: return L("ファイル")
        }
    }

    /// 印刷してインクを使いすぎないよう、地は白にし、色は iOS のシステムカラーの小さなアイコンと線だけに使う。
    static let style = """
    @page { size: A4; margin: 0; }
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body { width: 210mm; height: 297mm; padding: 8mm 9mm; background: #fff;
           font-family: -apple-system, "SF Pro Text", "Hiragino Sans", sans-serif;
           color: #1C1C1E; font-size: 10.6pt; line-height: 1.36; display: flex; flex-direction: column; }
    header { display: flex; align-items: baseline; justify-content: space-between; margin: 0 1mm 3mm; }
    h1 { font-size: 21pt; font-weight: 700; letter-spacing: -0.02em; }
    h1 span { color: #8E8E93; font-weight: 600; margin-left: 2mm; }
    .legend { font-size: 8pt; color: #8E8E93; }
    main { column-count: 2; column-gap: 4mm; column-fill: balance; flex: 1; }
    section { display: inline-block; width: 100%; break-inside: avoid; margin-bottom: 3.6mm; background: #fff; border-radius: 2.4mm;
              overflow: hidden; border: 0.3mm solid #D1D1D6; }
    h2 { display: flex; align-items: center; gap: 2mm; font-size: 11pt; font-weight: 700; padding: 2.2mm 2.8mm 1.8mm;
         letter-spacing: -0.01em; position: relative; }
    h2::after { content: ""; position: absolute; left: 2.8mm; right: 2.8mm; bottom: 0; height: 0.25mm; background: #E5E5EA; }
    h2 .i { display: inline-flex; align-items: center; justify-content: center; width: 5.8mm; height: 5.8mm; border-radius: 1.3mm;
            color: #fff; font-size: 9pt; font-weight: 700; flex: 0 0 auto; }
    h3 { font-size: 8.4pt; font-weight: 600; color: #8E8E93; padding: 1.6mm 2.8mm 0.6mm;
         letter-spacing: 0.02em; }
    .r { display: flex; align-items: baseline; gap: 2.5mm; padding: 1.15mm 2.8mm; position: relative; }
    .r + .r::before { content: ""; position: absolute; left: 2.8mm; right: 2.8mm; top: 0; height: 0.2mm; background: #EBEBF0; }
    .k { flex: 0 0 34mm; font-weight: 600; }
    .k.wide { flex-basis: 40mm; }
    .d { flex: 1; }
    .grid3 { display: grid; grid-template-columns: repeat(3, 1fr); gap: 1.4mm 2mm; padding: 1.2mm 2.8mm 2mm; }
    kbd { font-family: "SF Mono", Menlo, monospace; font-size: 9pt; white-space: nowrap; font-weight: 600; background: #fff; border-radius: 0.8mm;
          padding: 0 1.1mm; color: #1C1C1E; border: 0.25mm solid #C7C7CC; }
    code { font-family: "SF Mono", Menlo, monospace; font-size: 8.6pt; white-space: nowrap; color: #007AFF; }
    footer { margin: auto 1mm 0; padding-top: 1.5mm; font-size: 7.8pt; color: #8E8E93; display: flex; justify-content: space-between; }
    """
}
