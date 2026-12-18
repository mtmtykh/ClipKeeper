import Foundation

/// 研究向けの整形の設定。
public struct AcademicSettings: Codable, Equatable, Sendable {
    // コピーしたときの自動整形（初期値はオフ）
    public var autoFormatOnCopy = false
    /// PDF を表示するアプリからのコピーだけに当てる。
    public var autoFormatOnlyFromPDFApps = true
    public var autoPDFRepair = true
    public var autoWidth = false
    public var autoPunctuation = false

    /// 画面の文字の読み取り（⌃⌘S）の結果も PDF の改行修復に通す。
    public var repairScreenText = true

    // 数式
    public var formulaOutput = FormulaOutput.latex
    public var formulaDelimiter = FormulaDelimiter.none
    /// 貼り先のアプリごとの数式の形。ここにないアプリには formulaOutput を使う。
    public var formulaAppRules = FormulaAppRule.defaults
    /// 数式をどこで読むか。
    public var formulaEngine = FormulaEngine.localModel
    /// Gemini のモデルの名前。キーは設定のファイルではなくキーチェーンに置く。
    public var geminiModel = "gemini-flash-lite-latest"

    // 句読点と単位
    public var punctuationStyle = Typography.PunctuationStyle.touten
    public var unitStyle = Typography.UnitStyle.space

    // BibTeX
    public var bib = BibTeX.Options()
    /// 引用キーを探す .bib ファイル（~ を使える）。
    public var bibFile = ""
    public var citeCommand = "cite"

    public init() {}

    public static let pdfApps: Set<String> = [
        "com.apple.Preview", "com.adobe.Acrobat.Pro", "com.adobe.Reader", "net.sourceforge.skim-app.skim",
        "com.readdle.PDFExpert-Mac", "com.readdle.pdfexpert-mac", "com.zotero.zotero", "org.zotero.zotero",
        "com.mendeley.Mendeley-Desktop", "com.papersapp.papers", "com.goodnotesapp.x", "com.marginnote.MarginNote3",
        "com.highlightsapp.Highlights", "com.google.Chrome", "com.apple.Safari", "company.thebrowser.Browser", "org.mozilla.firefox",
    ]

    /// 貼り先のアプリに合う数式の形。
    public func formulaOutput(forTarget bundleID: String?) -> FormulaOutput {
        guard let bundleID else { return formulaOutput }
        return formulaAppRules.first { $0.bundleID == bundleID }?.output ?? formulaOutput
    }

    /// 数式を、貼り先に合う形の文にする（LaTeX なら囲みを付ける）。
    public func formulaText(latex: String, unicode: String, forTarget bundleID: String?) -> String {
        formulaOutput(forTarget: bundleID) == .latex ? formulaDelimiter.wrap(latex) : unicode
    }

    public var bibFileURL: URL? {
        bibFile.isEmpty ? nil : URL(fileURLWithPath: (bibFile as NSString).expandingTildeInPath)
    }
}

public enum FormulaEngine: String, Codable, CaseIterable, Sendable {
    /// この Mac の中だけ（画像処理と見本合わせ）
    case local
    /// この Mac の中の学習済みの模型（入っていれば）
    case localModel
    /// Gemini API（だめならこの Mac で読む）
    case gemini
}

public enum FormulaOutput: String, Codable, CaseIterable, Sendable {
    case latex, unicode
}

/// 貼り先のアプリと、そこで使う数式の形。
public struct FormulaAppRule: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var bundleID: String
    public var name: String
    public var output: FormulaOutput
    public var id: String { bundleID }

    public init(bundleID: String, name: String, output: FormulaOutput) {
        self.bundleID = bundleID
        self.name = name
        self.output = output
    }

    /// チャットや文書のアプリは記号の文字、TeX を書くアプリは LaTeX。
    public static let defaults: [FormulaAppRule] = [
        .init(bundleID: "com.tinyspeck.slackmacgap", name: "Slack", output: .unicode),
        .init(bundleID: "jp.naver.line.mac", name: "LINE", output: .unicode),
        .init(bundleID: "com.apple.MobileSMS", name: "メッセージ", output: .unicode),
        .init(bundleID: "com.hnc.Discord", name: "Discord", output: .unicode),
        .init(bundleID: "com.microsoft.teams2", name: "Microsoft Teams", output: .unicode),
        .init(bundleID: "com.apple.mail", name: "メール", output: .unicode),
        .init(bundleID: "com.apple.Notes", name: "メモ", output: .unicode),
        .init(bundleID: "com.microsoft.Word", name: "Microsoft Word", output: .unicode),
        .init(bundleID: "com.apple.iWork.Pages", name: "Pages", output: .unicode),
        .init(bundleID: "com.microsoft.Powerpoint", name: "Microsoft PowerPoint", output: .unicode),
        .init(bundleID: "com.apple.iWork.Keynote", name: "Keynote", output: .unicode),
        .init(bundleID: "TeXShop", name: "TeXShop", output: .latex),
        .init(bundleID: "com.microsoft.VSCode", name: "Visual Studio Code", output: .latex),
        .init(bundleID: "md.obsidian", name: "Obsidian", output: .latex),
    ]
}

public enum FormulaDelimiter: String, Codable, CaseIterable, Sendable {
    /// そのまま
    case none
    /// $…$
    case inline
    /// \[…\]
    case display

    public func wrap(_ s: String) -> String {
        switch self {
        case .none: return s
        case .inline: return "$\(s)$"
        case .display: return "\\[\(s)\\]"
        }
    }
}

/// パネルで1つのキーで当てる変換。
public enum TextTransform: String, CaseIterable, Sendable {
    case pdfRepair, toLaTeX, toUnicode, bibtex, punctuation, width, units

    public func apply(_ s: String, settings: AcademicSettings) throws -> String {
        switch self {
        case .pdfRepair: return PDFTextRepair.repair(s)
        case .toLaTeX: return MathSymbols.toLaTeX(s)
        case .toUnicode: return MathSymbols.toUnicode(s)
        case .bibtex: return try BibTeX.normalize(s, options: settings.bib)
        case .punctuation: return Typography.punctuation(s, to: settings.punctuationStyle)
        case .width: return Typography.normalizeWidth(s)
        case .units: return Typography.units(s, style: settings.unitStyle)
        }
    }

    /// コピーしたときの自動整形。変わらなければ nil。
    public static func autoFormat(_ s: String, sourceBundleID: String?, settings: AcademicSettings) -> String? {
        guard settings.autoFormatOnCopy else { return nil }
        if settings.autoFormatOnlyFromPDFApps, !AcademicSettings.pdfApps.contains(sourceBundleID ?? "") { return nil }
        // BibTeX はそれだけを整える
        if BibTeX.looksLikeBibTeX(s) { return nil }
        var out = s
        if settings.autoPDFRepair { out = PDFTextRepair.repair(out) }
        if settings.autoWidth { out = Typography.normalizeWidth(out) }
        if settings.autoPunctuation { out = Typography.punctuation(out, to: settings.punctuationStyle) }
        return out == s ? nil : out
    }
}
