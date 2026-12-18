import Foundation
import Testing
@testable import ClipKeeperCore

struct Pair: CustomTestStringConvertible, Sendable {
    let input: String
    let expected: String
    init(_ i: String, _ e: String) { input = i; expected = e }
    var testDescription: String { input.replacingOccurrences(of: "\n", with: "⏎") }
}

@Suite struct PDFRepairTests {
    static let cases: [Pair] = [
        Pair("experi-\nmental results", "experimental results"),
        Pair("The experi-\nments show", "The experiments show"),
        Pair("neural net-\nworks are", "neural networks are"),
        Pair("self-\nattention layers", "self-attention layers"),
        Pair("state-of-the-\nart methods", "state-of-the-art methods"),
        Pair("well-\nknown result", "well-known result"),
        Pair("see Fig-\nure 3", "see Figure 3"),
        Pair("data-\ndriven approach", "data-driven approach"),
        Pair("Bayes-\nian inference", "Bayesian inference"),
        Pair("pro-\nposed method", "proposed method"),
        Pair("in-\nformation theory", "information theory"),
        Pair("Hidden Markov-\nModels", "Hidden Markov-Models"),
        Pair("GPT-\n4 model", "GPT-4 model"),
        Pair("This is a line\nthat continues here.", "This is a line that continues here."),
        Pair("First sentence.\nSecond sentence.", "First sentence. Second sentence."),
        Pair("Para one\nline two.\n\nPara two.", "Para one line two.\n\nPara two."),
        Pair("  leading spaces\n  and more  ", "leading spaces and more"),
        Pair("line one\r\nline two", "line one line two"),
        Pair("これは日本語の\n文章です。", "これは日本語の文章です。"),
        Pair("こ れ は 文 字 間 の 空 白", "これは文字間の空白"),
        Pair("深層学習 (deep learning) は", "深層学習 (deep learning) は"),
        Pair("日本語と English words が\n混ざる", "日本語と English words が混ざる"),
        Pair("提案手法は、\n高速である。", "提案手法は、高速である。"),
        Pair("結果を示す。\n次に", "結果を示す。次に"),
        Pair("「引用」\nである", "「引用」である"),
        Pair("multi-\nmodal learning", "multimodal learning"),
        Pair("op-\ntimization", "optimization"),
        Pair("com-\nputational cost", "computational cost"),
        Pair("long-\nterm memory", "long-term memory"),
        Pair("no hyphen at end -\nnext", "no hyphen at end - next"),
        Pair("double--\ndash", "double-- dash"),
        Pair("a\nb\nc", "a b c"),
        Pair("", ""),
    ]

    @Test(arguments: cases) func repair(_ c: Pair) {
        #expect(PDFTextRepair.repair(c.input) == c.expected)
    }

    @Test func fastEnough() {
        let line = "The experi-\nmental results of neural net-\nworks show that the pro-\nposed method is effective.\n"
        let text = String(repeating: line, count: 10_000 / line.count + 1)
        WordList.shared.preload()
        let start = Date()
        _ = PDFTextRepair.repair(text)
        let ms = Date().timeIntervalSince(start) * 1000
        #expect(ms < 50, "1万文字で \(ms) ms")
    }
}

@Suite struct MathSymbolTests {
    static let toTeX: [Pair] = [
        Pair("α + β", "\\alpha + \\beta"),
        Pair("x ≤ y", "x \\leq y"),
        Pair("a ≥ b", "a \\geq b"),
        Pair("x ≠ 0", "x \\neq 0"),
        Pair("∑ᵢ xᵢ", "\\sum_i x_i"),
        Pair("x²", "x^2"),
        Pair("x¹⁰", "x^{10}"),
        Pair("e⁻ˣ", "e^{-x}"),
        Pair("aₙ₊₁", "a_{n+1}"),
        Pair("½", "\\frac{1}{2}"),
        Pair("√x", "\\sqrt{x}"),
        Pair("√(x+1)", "\\sqrt{x+1}"),
        Pair("∫₀¹ f(x)dx", "\\int_0^1 f(x)dx"),
        Pair("θ ∈ ℝ", "\\theta \\in \\mathbb{R}"),
        Pair("A ⊆ B", "A \\subseteq B"),
        Pair("∀x ∃y", "\\forall x \\exists y"),
        Pair("f: X → Y", "f: X \\to Y"),
        Pair("p ⇒ q", "p \\Rightarrow q"),
        Pair("σ²", "\\sigma^2"),
        Pair("κ", "\\kappa"),
        Pair("Δt", "\\Delta t"),
        Pair("∞", "\\infty"),
        Pair("∂f/∂x", "\\partial f/\\partial x"),
        Pair("∇·E", "\\nabla\\cdot E"),
        Pair("a × b", "a \\times b"),
        Pair("±1", "\\pm1"),
        Pair("x ≈ 3.14", "x \\approx 3.14"),
        Pair("μ = 0", "\\mu = 0"),
        Pair("Ω", "\\Omega"),
        Pair("plain text", "plain text"),
        Pair("Xᵀ", "X^T"),
        Pair("𝔼[X]", "\\mathbb{E}[X]"),
        Pair("A ∪ B ∩ C", "A \\cup B \\cap C"),
        Pair("∅", "\\emptyset"),
        Pair("λx", "\\lambda x"),
    ]

    static let toUni: [Pair] = [
        Pair("\\alpha + \\beta", "α + β"),
        Pair("$x \\leq y$", "x ≤ y"),
        Pair("x^2", "x²"),
        Pair("x^{10}", "x¹⁰"),
        Pair("a_{n+1}", "aₙ₊₁"),
        Pair("\\frac{a}{b}", "a/b"),
        Pair("\\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}", "(-b ± √(b² - 4ac))/2a"),
        Pair("\\sqrt{x}", "√x"),
        Pair("\\sqrt[3]{x}", "∛x"),
        Pair("\\sum_{i=1}^{n} x_i", "∑ᵢ₌₁ⁿ xᵢ"),
        Pair("\\int_0^\\infty e^{-x} dx", "∫₀^∞ e⁻ˣ dx"),
        Pair("\\mathbb{R}", "ℝ"),
        Pair("\\mathrm{d}x", "dx"),
        Pair("\\left( x \\right)", "( x )"),
        Pair("10\\,\\mathrm{mm}", "10 mm"),
        Pair("\\sigma^2", "σ²"),
        Pair("\\kappa", "κ"),
        Pair("\\theta \\in \\Theta", "θ ∈ Θ"),
        Pair("\\hat{x}", "x̂"),
        Pair("\\sin x + \\cos y", "sin x + cos y"),
        Pair("\\[ E = mc^2 \\]", "E = mc²"),
        Pair("x \\to \\infty", "x → ∞"),
        Pair("A \\subseteq B", "A ⊆ B"),
        Pair("\\text{if } x > 0", "if  x > 0"),
        Pair("p_{\\theta}(x)", "p_θ(x)"),
        Pair("\\unknowncmd", "\\unknowncmd"),
        Pair("a \\cdot b", "a · b"),
        Pair("\\{x\\}", "{x}"),
        Pair("\\mathbf{W}^\\top", "W^⊤"),
        Pair("\\lambda_{\\max}", "λₘₐₓ"),
        Pair("x_{\\mathrm{best}}", "x_best"),
    ]

    @Test(arguments: toTeX) func unicodeToLaTeX(_ c: Pair) {
        #expect(MathSymbols.toLaTeX(c.input) == c.expected)
    }

    @Test(arguments: toUni) func laTeXToUnicode(_ c: Pair) {
        #expect(MathSymbols.toUnicode(c.input) == c.expected)
    }
}

@Suite struct TypographyTests {
    @Test(arguments: [
        Pair("今日は、晴れ。", "今日は，晴れ．"),
        Pair("A、B、C。", "A，B，C．"),
        Pair("すでに，統一．", "すでに，統一．"),
    ]) func toCommaPeriod(_ c: Pair) {
        #expect(Typography.punctuation(c.input, to: .commaPeriod) == c.expected)
    }

    @Test(arguments: [
        Pair("今日は，晴れ．", "今日は、晴れ。"),
        Pair("混在、文，です．", "混在、文、です。"),
    ]) func toTouten(_ c: Pair) {
        #expect(Typography.punctuation(c.input, to: .touten) == c.expected)
    }

    @Test func toCommaMaru() {
        #expect(Typography.punctuation("今日は、晴れ．", to: .commaMaru) == "今日は，晴れ。")
    }

    @Test(arguments: [
        Pair("ＡＢＣ１２３", "ABC123"),
        Pair("（注）", "(注)"),
        Pair("ｘ＝１０", "x=10"),
        Pair("日本語，のまま．", "日本語，のまま．"),
        Pair("a−b", "a-b"),
        Pair("「かぎ」", "「かぎ」"),
    ]) func width(_ c: Pair) {
        #expect(Typography.normalizeWidth(c.input) == c.expected)
    }

    @Test(arguments: [
        Pair("10mm", "10 mm"),
        Pair("10 mm", "10 mm"),
        Pair("3.5kg of", "3.5 kg of"),
        Pair("5GHz band", "5 GHz band"),
        Pair("25°C", "25°C"),
        Pair("50%", "50%"),
        Pair("100ms latency", "100 ms latency"),
        Pair("10 apples", "10 apples"),
        Pair("2nd place", "2nd place"),
        Pair("Figure 3 A", "Figure 3 A"),
        Pair("in 2020, we", "in 2020, we"),
        Pair("16GB RAM", "16 GB RAM"),
        Pair("v2", "v2"),
        Pair("5μm", "5 μm"),
    ]) func unitsSpace(_ c: Pair) {
        #expect(Typography.units(c.input, style: .space) == c.expected)
    }

    @Test(arguments: [
        Pair("10mm", "10\\,\\mathrm{mm}"),
        Pair("3 kg", "3\\,\\mathrm{kg}"),
        Pair("25°C", "25\\,^\\circ\\mathrm{C}"),
        Pair("50%", "50\\%"),
        Pair("5μm", "5\\,\\mu\\mathrm{m}"),
        Pair("Table 2 shows 4 s", "Table 2 shows 4\\,\\mathrm{s}"),
    ]) func unitsLaTeX(_ c: Pair) {
        #expect(Typography.units(c.input, style: .latex) == c.expected)
    }

    @Test func unitsSiunitx() {
        #expect(Typography.units("10mm", style: .siunitx) == "\\qty{10}{mm}")
        #expect(Typography.units("25°C", style: .siunitx) == "\\qty{25}{\\degreeCelsius}")
    }
}

@Suite struct BibTeXTests {
    static let scholar = """
    @article{vaswani2017attention,
      title={Attention is all you need},
      author={Vaswani, Ashish and Shazeer, Noam and Parmar, Niki},
      journal={Advances in neural information processing systems},
      volume={30},
      year={2017},
      url={https://example.com},
      abstract={The dominant {sequence} transduction models...}
    }
    """

    @Test func parsesNestedBraces() throws {
        let e = try #require(try BibTeX.parse(Self.scholar).first)
        #expect(e.type == "article")
        #expect(e.key == "vaswani2017attention")
        #expect(e["title"] == "Attention is all you need")
        #expect(e["abstract"] == "The dominant {sequence} transduction models...")
        #expect(e.fields.count == 7)
    }

    @Test func parsesQuotesNumbersAndConcat() throws {
        let text = #"@inproceedings{k1, title = "A {GPU} Study", year = 2020, note = "a" # " b", pages={1--10}}"#
        let e = try #require(try BibTeX.parse(text).first)
        #expect(e["title"] == "A {GPU} Study")
        #expect(e["year"] == "2020")
        #expect(e["note"] == "a b")
        #expect(e["pages"] == "1--10")
    }

    @Test func parsesParenthesesAndSkipsComments() throws {
        let text = "@comment{ignore me}\n@string{jn = {J}}\n@misc(k2, author = {Doe, J.}, year={2001})"
        let list = try BibTeX.parse(text)
        #expect(list.count == 1 && list[0].key == "k2" && list[0].type == "misc")
    }

    @Test func multipleEntries() throws {
        let list = try BibTeX.parse(Self.scholar + "\n\n" + "@book{b1, title={Book}, author={Knuth, Donald E.}, year={1984}}")
        #expect(list.map(\.key) == ["vaswani2017attention", "b1"])
    }

    @Test func unterminatedThrows() {
        #expect(throws: BibTeX.ParseError.self) { try BibTeX.parse("@article{k, title={open") }
    }

    @Test func normalizeRemovesFieldsAndRegeneratesKey() throws {
        let out = try BibTeX.normalize(Self.scholar)
        #expect(out.hasPrefix("@article{vaswani2017attention,"))
        #expect(!out.contains("url"))
        #expect(!out.contains("abstract"))
        #expect(out.contains("  title   = {Attention is all you need},"))
        #expect(out.contains("  volume  = 30,"))
        #expect(out.hasSuffix("}"))
    }

    @Test(arguments: [
        ("[auth][year][title]", "vaswani2017attention"),
        ("[Auth][year]", "Vaswani2017"),
        ("[auth]_[year]_[Title]", "vaswani_2017_Attention"),
        ("[Auth][year][shorttitle]", "Vaswani2017AttentionAllYou"),
    ]) func keyPatterns(_ pattern: String, _ expected: String) throws {
        let e = try #require(try BibTeX.parse(Self.scholar).first)
        #expect(BibTeX.citeKey(for: e, pattern: pattern) == expected)
    }

    @Test(arguments: [
        ("Vaswani, Ashish and Shazeer, Noam", "Vaswani"),
        ("Ashish Vaswani and Noam Shazeer", "Vaswani"),
        ("{\\\"O}zg{\\\"u}r, Arzucan", "Ozgur"),
        ("van der Maaten, Laurens", "Maaten"),
        ("田中 太郎 and 鈴木 花子", "太郎"),
        ("田中, 太郎", "田中"),
    ]) func firstAuthor(_ authors: String, _ expected: String) {
        #expect(BibTeX.asciiKey(BibTeX.firstAuthorLastName(authors)) == BibTeX.asciiKey(expected))
    }

    @Test func duplicateKeysGetSuffix() throws {
        let text = "@article{a, author={Smith, J}, year={2020}, title={Deep nets}}\n@article{b, author={Smith, K}, year={2020}, title={Deep trees}}"
        let out = try BibTeX.normalize(text)
        #expect(out.contains("@article{smith2020deep,"))
        #expect(out.contains("@article{smith2020deepa,"))
    }

    @Test func accentsInKey() throws {
        let e = BibEntry(type: "article", key: "x", fields: [("author", "Müller, Hans"), ("year", "2019"), ("title", "Über alles")])
        #expect(BibTeX.citeKey(for: e, pattern: "[auth][year][title]") == "muller2019uber")
    }

    @Test(arguments: [
        ("as shown by Vaswani et al. (2017)", "Vaswani", "2017"),
        ("(Vaswani et al., 2017)", "Vaswani", "2017"),
        ("Smith and Lee (2019) argued", "Smith", "2019"),
        ("Knuth 1984", "Knuth", "1984"),
        ("田中ら (2021) は", "田中", "2021"),
    ]) func detectsCitations(_ text: String, _ author: String, _ year: String) {
        let found = BibTeX.citations(in: text)
        #expect(found.contains { $0.author == author && $0.year == year })
    }

    @Test func findsCiteInLibrary() throws {
        let lib = try BibTeX.parse(Self.scholar + "\n@book{knuth84, author={Knuth, Donald E.}, title={The TeXbook}, year={1984}}")
        let c = BibTeX.findCitations(in: "Vaswani et al. (2017) and Knuth (1984)", library: lib)
        #expect(c.map(\.key) == ["vaswani2017attention", "knuth84"])
        #expect(BibTeX.citeCommand(c.map(\.key)) == "\\cite{vaswani2017attention,knuth84}")
    }

    @Test func detection() {
        #expect(BibTeX.looksLikeBibTeX(Self.scholar))
        #expect(!BibTeX.looksLikeBibTeX("@someone hello"))
    }
}

@Suite struct AcademicIntegrationTests {
    @Test func autoFormatOnlyWhenEnabledAndFromPDFApp() {
        var s = AcademicSettings()
        let text = "experi-\nmental"
        #expect(TextTransform.autoFormat(text, sourceBundleID: "com.apple.Preview", settings: s) == nil)
        s.autoFormatOnCopy = true
        #expect(TextTransform.autoFormat(text, sourceBundleID: "com.apple.Preview", settings: s) == "experimental")
        #expect(TextTransform.autoFormat(text, sourceBundleID: "com.apple.dt.Xcode", settings: s) == nil)
        s.autoFormatOnlyFromPDFApps = false
        #expect(TextTransform.autoFormat(text, sourceBundleID: "com.apple.dt.Xcode", settings: s) == "experimental")
        #expect(TextTransform.autoFormat("already fine", sourceBundleID: nil, settings: s) == nil)
        #expect(TextTransform.autoFormat("@article{k, title={a}}", sourceBundleID: nil, settings: s) == nil)
    }

    @Test func rawTextIsKeptAndDeletedWithItem() throws {
        let (store, _) = try makeStore()
        let id = try store.record(.text("experimental"), source: app).id
        try store.saveRaw(clipID: id, rawText: "experi-\nmental")
        #expect(try store.rawText(clipID: id) == "experi-\nmental")
        try store.delete(ids: [id])
        #expect(try store.rawText(clipID: id) == nil)
    }

    @Test func transformsUseSettings() throws {
        var s = AcademicSettings()
        s.unitStyle = .latex
        #expect(try TextTransform.units.apply("10mm", settings: s) == "10\\,\\mathrm{mm}")
        s.punctuationStyle = .commaPeriod
        #expect(try TextTransform.punctuation.apply("あ、い。", settings: s) == "あ，い．")
        #expect(FormulaDelimiter.inline.wrap("x^2") == "$x^2$")
    }

    @Test func defaultPanelKeysDoNotConflict() {
        #expect(KeyBindings.defaults.conflicts().isEmpty)
        #expect(KeyBindings.defaults.panelAction(keyCode: KeyCodes.j, modifiers: [.control])?.action == .pasteLaTeX)
    }
}

/// Word と PowerPoint の UnicodeMath でも組み立てられ、チャットでも意味が変わらない形。
struct UnicodeMathFriendlyTests {
    @Test func fractionKeepsGrouping() {
        #expect(MathSymbols.toUnicode(#"\frac{a+b}{c}"#) == "(a+b)/c")
        #expect(MathSymbols.toUnicode(#"\frac{1}{2}"#) == "1/2")
        #expect(MathSymbols.toUnicode(#"\frac{x^2}{y_i}"#) == "x²/yᵢ")
        #expect(MathSymbols.toUnicode(#"\frac{a}{b-c}"#) == "a/(b-c)")
    }

    @Test func superscriptThatCannotBeRaisedIsParenthesized() {
        #expect(MathSymbols.toUnicode(#"e^{i\pi}+1=0"#) == "e^(iπ)+1=0")
        #expect(MathSymbols.toUnicode(#"x^{2}+y^{2}"#) == "x²+y²")
    }

    @Test func matricesAndCases() {
        #expect(MathSymbols.toUnicode(#"\begin{pmatrix}a&b\\c&d\end{pmatrix}"#) == "(■(a&b@c&d))")
        #expect(MathSymbols.toUnicode(#"A=\begin{bmatrix}1&0\\0&1\end{bmatrix}"#) == "A=[■(1&0@0&1)]")
        #expect(MathSymbols.toUnicode(#"|x|=\begin{cases}x&x\geq 0\\-x&x<0\end{cases}"#) == "|x|={■(x&x≥ 0@-x&x<0)┤")
    }
}
