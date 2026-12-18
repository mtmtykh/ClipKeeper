import Foundation

/// F-03: Unicode の数式記号と LaTeX の相互変換。
public enum MathSymbols {
    /// Unicode → LaTeX のコマンド（文字のあとに文字が続くとき空白が要るもの）。
    public static let commands: [(Character, String)] = [
        // ギリシャ文字（小文字）
        ("α", "alpha"), ("β", "beta"), ("γ", "gamma"), ("δ", "delta"), ("ε", "epsilon"), ("ϵ", "epsilon"), ("ζ", "zeta"),
        ("η", "eta"), ("θ", "theta"), ("ϑ", "vartheta"), ("ι", "iota"), ("κ", "kappa"), ("λ", "lambda"), ("μ", "mu"),
        ("ν", "nu"), ("ξ", "xi"), ("π", "pi"), ("ϖ", "varpi"), ("ρ", "rho"), ("ϱ", "varrho"), ("σ", "sigma"), ("ς", "varsigma"),
        ("τ", "tau"), ("υ", "upsilon"), ("φ", "phi"), ("ϕ", "phi"), ("χ", "chi"), ("ψ", "psi"), ("ω", "omega"),
        // ギリシャ文字（大文字）
        ("Γ", "Gamma"), ("Δ", "Delta"), ("Θ", "Theta"), ("Λ", "Lambda"), ("Ξ", "Xi"), ("Π", "Pi"), ("Σ", "Sigma"),
        ("Υ", "Upsilon"), ("Φ", "Phi"), ("Ψ", "Psi"), ("Ω", "Omega"),
        // 関係
        ("≤", "leq"), ("≥", "geq"), ("≠", "neq"), ("≈", "approx"), ("≡", "equiv"), ("∼", "sim"), ("≃", "simeq"), ("≅", "cong"),
        ("∝", "propto"), ("≪", "ll"), ("≫", "gg"), ("≺", "prec"), ("≻", "succ"), ("⊥", "perp"), ("∥", "parallel"),
        ("≜", "triangleq"), ("≔", "coloneqq"), ("⩽", "leqslant"), ("⩾", "geqslant"),
        // 演算
        ("×", "times"), ("÷", "div"), ("±", "pm"), ("∓", "mp"), ("·", "cdot"), ("⋅", "cdot"), ("∘", "circ"), ("⊗", "otimes"),
        ("⊕", "oplus"), ("⊙", "odot"), ("∗", "ast"), ("†", "dagger"), ("⋆", "star"),
        // 大きな記号
        ("∑", "sum"), ("∏", "prod"), ("∫", "int"), ("∬", "iint"), ("∭", "iiint"), ("∮", "oint"), ("⋃", "bigcup"), ("⋂", "bigcap"),
        // 集合・論理
        ("∈", "in"), ("∉", "notin"), ("∋", "ni"), ("⊂", "subset"), ("⊃", "supset"), ("⊆", "subseteq"), ("⊇", "supseteq"),
        ("∪", "cup"), ("∩", "cap"), ("∅", "emptyset"), ("∀", "forall"), ("∃", "exists"), ("∄", "nexists"), ("¬", "neg"),
        ("∧", "land"), ("∨", "lor"), ("⊢", "vdash"), ("⊨", "models"), ("∖", "setminus"),
        // 矢印
        ("→", "to"), ("←", "leftarrow"), ("↔", "leftrightarrow"), ("⇒", "Rightarrow"), ("⇐", "Leftarrow"), ("⇔", "Leftrightarrow"),
        ("↦", "mapsto"), ("↑", "uparrow"), ("↓", "downarrow"), ("⟶", "longrightarrow"), ("⟹", "implies"), ("⟺", "iff"),
        // その他
        ("∞", "infty"), ("∂", "partial"), ("∇", "nabla"), ("√", "sqrt"), ("ℏ", "hbar"), ("ℓ", "ell"), ("ℜ", "Re"), ("ℑ", "Im"),
        ("ℵ", "aleph"), ("∠", "angle"), ("′", "prime"), ("…", "ldots"), ("⋯", "cdots"), ("⋮", "vdots"), ("⋱", "ddots"),
        ("⟨", "langle"), ("⟩", "rangle"), ("⌊", "lfloor"), ("⌋", "rfloor"), ("⌈", "lceil"), ("⌉", "rceil"),
        ("‖", "|"),
    ]

    /// 黒板太字など。
    public static let mathbb: [Character: String] = ["ℝ": "R", "ℕ": "N", "ℤ": "Z", "ℚ": "Q", "ℂ": "C", "ℙ": "P", "𝔼": "E"]

    static let superscripts: [Character: Character] = [
        "⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9",
        "⁺": "+", "⁻": "-", "⁼": "=", "⁽": "(", "⁾": ")", "ⁿ": "n", "ⁱ": "i", "ᵀ": "T", "ᵃ": "a", "ᵇ": "b", "ᶜ": "c",
        "ᵈ": "d", "ᵉ": "e", "ᶠ": "f", "ᵍ": "g", "ʰ": "h", "ʲ": "j", "ᵏ": "k", "ˡ": "l", "ᵐ": "m", "ᵒ": "o", "ᵖ": "p",
        "ʳ": "r", "ˢ": "s", "ᵗ": "t", "ᵘ": "u", "ᵛ": "v", "ʷ": "w", "ˣ": "x", "ʸ": "y", "ᶻ": "z", "ᴴ": "H",
    ]
    static let subscripts: [Character: Character] = [
        "₀": "0", "₁": "1", "₂": "2", "₃": "3", "₄": "4", "₅": "5", "₆": "6", "₇": "7", "₈": "8", "₉": "9",
        "₊": "+", "₋": "-", "₌": "=", "₍": "(", "₎": ")", "ₐ": "a", "ₑ": "e", "ₒ": "o", "ₓ": "x", "ₕ": "h", "ₖ": "k",
        "ₗ": "l", "ₘ": "m", "ₙ": "n", "ₚ": "p", "ₛ": "s", "ₜ": "t", "ᵢ": "i", "ⱼ": "j", "ᵣ": "r", "ᵤ": "u", "ᵥ": "v",
    ]
    static let fractions: [Character: (String, String)] = [
        "½": ("1", "2"), "⅓": ("1", "3"), "⅔": ("2", "3"), "¼": ("1", "4"), "¾": ("3", "4"), "⅕": ("1", "5"),
        "⅙": ("1", "6"), "⅛": ("1", "8"),
    ]

    static let toLatexMap: [Character: String] = Dictionary(commands.map { ($0.0, $0.1) }, uniquingKeysWith: { a, _ in a })
    static let fromLatexMap: [String: Character] = {
        var m: [String: Character] = [:]
        for (c, name) in commands where m[name] == nil { m[name] = c }
        // 別名
        m["le"] = "≤"; m["ge"] = "≥"; m["ne"] = "≠"; m["rightarrow"] = "→"; m["varepsilon"] = "ε"; m["varphi"] = "φ"
        m["lnot"] = "¬"; m["wedge"] = "∧"; m["vee"] = "∨"; m["dots"] = "…"; m["circ"] = "∘"
        m["Longrightarrow"] = "⟹"; m["infin"] = "∞"; m["cdotp"] = "·"; m["prime"] = "′"; m["|"] = "‖"; m["top"] = "⊤"; m["intercal"] = "⊺"; m["dagger"] = "†"
        return m
    }()
    static let superReverse: [Character: Character] = Dictionary(superscripts.map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
    static let subReverse: [Character: Character] = Dictionary(subscripts.map { ($1, $0) }, uniquingKeysWith: { a, _ in a })

    // MARK: - Unicode → LaTeX

    public static func toLaTeX(_ s: String) -> String {
        let chars = Array(s)
        var out = ""
        out.reserveCapacity(s.utf8.count + 16)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if let sup = superscripts[c] {
                var run = String(sup); var j = i + 1
                while j < chars.count, let n = superscripts[chars[j]] { run.append(n); j += 1 }
                out += run.count == 1 ? "^\(run)" : "^{\(run)}"
                i = j; continue
            }
            if let sub = subscripts[c] {
                var run = String(sub); var j = i + 1
                while j < chars.count, let n = subscripts[chars[j]] { run.append(n); j += 1 }
                out += run.count == 1 ? "_\(run)" : "_{\(run)}"
                i = j; continue
            }
            if let (n, d) = fractions[c] { out += "\\frac{\(n)}{\(d)}"; i += 1; continue }
            if let bb = mathbb[c] { out += "\\mathbb{\(bb)}"; i += 1; continue }
            if c == "√" {
                // √x、√(x+1) → \sqrt{x}、\sqrt{x+1}
                if i + 1 < chars.count, chars[i + 1] == "(", let close = matching(chars, from: i + 1, open: "(", close: ")") {
                    out += "\\sqrt{\(toLaTeX(String(chars[(i + 2)..<close])))}"
                    i = close + 1; continue
                }
                var j = i + 1
                while j < chars.count, chars[j].isLetter || chars[j].isNumber { j += 1 }
                if j > i + 1 { out += "\\sqrt{\(String(chars[(i + 1)..<j]))}"; i = j; continue }
            }
            if let cmd = toLatexMap[c] {
                out += "\\" + cmd
                if i + 1 < chars.count, chars[i + 1].isLetter, chars[i + 1].isASCII { out += " " }
                i += 1; continue
            }
            out.append(c)
            i += 1
        }
        return out
    }

    static func matching(_ chars: [Character], from: Int, open: Character, close: Character) -> Int? {
        var depth = 0
        for k in from..<chars.count {
            if chars[k] == open { depth += 1 }
            if chars[k] == close { depth -= 1; if depth == 0 { return k } }
        }
        return nil
    }

    // MARK: - LaTeX → Unicode

    public static func toUnicode(_ s: String) -> String {
        var p = LaTeXReader(Array(stripMathDelimiters(s)))
        return p.read(until: nil)
    }

    static func stripMathDelimiters(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        for (a, b) in [("$$", "$$"), ("\\[", "\\]"), ("\\(", "\\)"), ("$", "$")] where t.hasPrefix(a) && t.hasSuffix(b) && t.count >= a.count + b.count {
            t = String(t.dropFirst(a.count).dropLast(b.count))
            break
        }
        return t.replacingOccurrences(of: "\\begin{equation}", with: "").replacingOccurrences(of: "\\end{equation}", with: "")
            .replacingOccurrences(of: "\\begin{equation*}", with: "").replacingOccurrences(of: "\\end{equation*}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 上付き・下付きの文字にできるか。
    static func asSuper(_ s: String) -> String? {
        var out = ""
        for c in s { guard let r = superReverse[c] else { return nil }; out.append(r) }
        return out
    }

    static func asSub(_ s: String) -> String? {
        var out = ""
        for c in s { guard let r = subReverse[c] else { return nil }; out.append(r) }
        return out
    }
}

/// LaTeX の数式を、読める Unicode の文に直す小さな読み手。
struct LaTeXReader {
    let c: [Character]
    var i = 0

    init(_ chars: [Character]) { c = chars }

    /// 1つのまとまり（{…} か、1文字か、1つのコマンド）を読む。
    mutating func readArgument() -> String {
        skipSpaces()
        guard i < c.count else { return "" }
        if c[i] == "{" {
            i += 1
            let s = read(until: "}")
            if i < c.count, c[i] == "}" { i += 1 }
            return s
        }
        if c[i] == "\\" { return readCommand() }
        let ch = c[i]; i += 1
        return String(ch)
    }

    mutating func skipSpaces() { while i < c.count, c[i] == " " { i += 1 } }

    mutating func read(until end: Character?) -> String {
        var out = ""
        while i < c.count {
            let ch = c[i]
            if let end, ch == end { return out }
            switch ch {
            case "\\":
                out += readCommand()
            case "^", "_":
                i += 1
                let arg = readArgument()
                if ch == "^" {
                    if let u = MathSymbols.asSuper(arg) { out += u } else { out += "^" + wrap(arg) }
                } else {
                    if let u = MathSymbols.asSub(arg) { out += u } else { out += "_" + wrap(arg) }
                }
            case "{":
                i += 1
                out += read(until: "}")
                if i < c.count { i += 1 }
            case "~":
                out += " "; i += 1
            case "&":
                out += " "; i += 1
            default:
                out.append(ch); i += 1
            }
        }
        return out
    }

    /// 上付き・下付きの文字にできないときの形。2 文字以上はかっこで囲む（e^(iπ)。Word の UnicodeMath でもこの形で組み立てられる）。
    /// 英字と数字だけの語（x_best）はそのまま。
    func wrap(_ s: String) -> String { s.count <= 1 || s.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) ? s : "(\(s))" }

    mutating func readCommand() -> String {
        i += 1 // \
        guard i < c.count else { return "" }
        // \, \; \! \  \\ など1文字のコマンド
        if !c[i].isLetter {
            let ch = c[i]; i += 1
            switch ch {
            case ",", ";", ":", " ": return " "
            case "!": return ""
            case "\\": return "\n"
            case "{", "}", "%", "$", "#", "_", "&": return String(ch)
            case "|": return "‖"
            default: return String(ch)
            }
        }
        var name = ""
        while i < c.count, c[i].isLetter { name.append(c[i]); i += 1 }
        switch name {
        case "frac", "dfrac", "tfrac":
            let n = readArgument(), d = readArgument()
            return "\(fracPart(n))/\(fracPart(d))"
        case "sqrt":
            skipSpaces()
            var index = ""
            if i < c.count, c[i] == "[" {
                i += 1; index = read(until: "]"); if i < c.count { i += 1 }
            }
            let arg = readArgument()
            let root = index == "3" ? "∛" : index == "4" ? "∜" : (index.isEmpty ? "√" : (MathSymbols.asSuper(index) ?? index) + "√")
            return root + (arg.count <= 1 ? arg : "(\(arg))")
        case "mathrm", "text", "textrm", "mathit", "mathbf", "boldsymbol", "operatorname", "textit", "textbf", "mathsf", "mathtt", "bm", "emph":
            return readArgument()
        case "mathbb":
            let a = readArgument()
            return MathSymbols.mathbb.first(where: { $0.value == a }).map { String($0.key) } ?? a
        case "mathcal", "mathscr", "mathfrak":
            return readArgument()
        case "left", "right", "big", "Big", "bigg", "Bigg", "bigl", "bigr", "Bigl", "Bigr", "displaystyle", "textstyle", "limits", "nolimits", "quad", "qquad":
            if name == "quad" || name == "qquad" { return " " }
            skipSpaces()
            if i < c.count, c[i] == "." { i += 1; return "" }
            return ""
        case "hat", "bar", "tilde", "vec", "dot", "ddot", "overline", "widehat", "widetilde":
            let a = readArgument()
            let mark: String = ["hat": "\u{0302}", "widehat": "\u{0302}", "bar": "\u{0304}", "overline": "\u{0305}",
                                "tilde": "\u{0303}", "widetilde": "\u{0303}", "vec": "\u{20D7}", "dot": "\u{0307}", "ddot": "\u{0308}"][name]!
            return a.count == 1 ? a + mark : a
        case "sin", "cos", "tan", "log", "ln", "exp", "max", "min", "lim", "sup", "inf", "det", "arg", "deg", "dim", "ker", "Pr", "sinh", "cosh", "tanh", "arcsin", "arccos", "arctan", "gcd", "sec", "csc", "cot", "argmax", "argmin":
            return name
        case "lbrace": return "{"
        case "rbrace": return "}"
        case "cdots", "ldots", "dots": return "…"
        case "label", "tag":
            _ = readArgument(); return ""
        case "begin":
            return readEnvironment(readArgument())
        default:
            if let u = MathSymbols.fromLatexMap[name] { return String(u) }
            return "\\" + name
        }
    }

    /// 行列と場合分けを、UnicodeMath の形にする（■(a&b@c&d)）。Word や PowerPoint で ⌃= を押すと組み立てられる。
    mutating func readEnvironment(_ env: String) -> String {
        let endMark = Array("\\end{\(env)}")
        var j = i
        while j + endMark.count <= c.count, Array(c[j..<(j + endMark.count)]) != endMark { j += 1 }
        let body = String(c[i..<min(j, c.count)])
        i = min(j + endMark.count, c.count)
        let rows = body.components(separatedBy: "\\\\")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { row in
                row.components(separatedBy: "&").map { cell in
                    var r = LaTeXReader(Array(cell.trimmingCharacters(in: .whitespaces)))
                    return r.read(until: nil).trimmingCharacters(in: .whitespaces)
                }.joined(separator: "&")
            }
        let grid = "■(" + rows.joined(separator: "@") + ")"
        switch env {
        case "pmatrix": return "(\(grid))"
        case "bmatrix": return "[\(grid)]"
        case "Bmatrix": return "{\(grid)}"
        case "vmatrix": return "|\(grid)|"
        case "Vmatrix": return "‖\(grid)‖"
        case "cases": return "{\(grid)┤"
        case "aligned", "align", "align*", "gathered", "split":
            // 並べた式は、行ごとに分ける
            return rows.map { $0.replacingOccurrences(of: "&", with: "") }.joined(separator: "\n")
        default: return grid
        }
    }

    func fracPart(_ s: String) -> String {
        // 上付き・下付きの文字（²、ᵢ など）は単純な文字として扱う。+ や − は単純ではない（a+b/c と読めてしまうため）。
        let simple = s.allSatisfy { $0.isLetter || $0.isNumber || "′·.".contains($0) || MathSymbols.superscripts[$0] != nil || MathSymbols.subscripts[$0] != nil }
        return simple && !s.isEmpty ? s : "(\(s))"
    }
}
