import Foundation

/// F-04: 句読点・全角半角・数値と単位の表記をそろえる。
public enum Typography {
    public enum PunctuationStyle: String, Codable, CaseIterable, Sendable {
        /// 「、。」
        case touten
        /// 「，．」
        case commaPeriod
        /// 「，。」
        case commaMaru
    }

    public static func punctuation(_ s: String, to style: PunctuationStyle) -> String {
        var out = ""
        out.reserveCapacity(s.utf8.count)
        for c in s {
            switch (c, style) {
            case ("、", .commaPeriod), ("、", .commaMaru): out.append("，")
            case ("。", .commaPeriod): out.append("．")
            case ("，", .touten): out.append("、")
            case ("．", .touten), ("．", .commaMaru): out.append("。")
            default: out.append(c)
            }
        }
        return out
    }

    /// 全角の英数字と記号（括弧、ハイフンなど）を半角にする。日本語の句読点とかぎ括弧はそのまま。
    public static func normalizeWidth(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.utf8.count)
        for scalar in s.unicodeScalars {
            switch scalar.value {
            case 0xFF0C, 0xFF0E: out.unicodeScalars.append(scalar) // ，．は句読点として残す
            case 0xFF01...0xFF5E: out.unicodeScalars.append(Unicode.Scalar(scalar.value - 0xFEE0)!)
            case 0x2212, 0x2010, 0x2011: out.append("-") // − ‐ ‑
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    public enum UnitStyle: String, Codable, CaseIterable, Sendable {
        /// 10 mm
        case space
        /// 10\,\mathrm{mm}
        case latex
        /// siunitx: \SI{10}{mm} ではなく \qty{10}{mm}
        case siunitx
    }

    /// よく使う単位。長いものから順に当てる。
    public static let units: [String] = {
        let base = ["m", "g", "s", "A", "K", "mol", "cd", "Hz", "N", "Pa", "J", "W", "C", "V", "F", "Ω", "S", "Wb", "T", "H",
                    "L", "eV", "B", "bit", "dB", "rad", "sr", "lm", "lx", "Bq", "Gy", "Sv"]
        let prefixes = ["", "k", "M", "G", "T", "m", "µ", "μ", "u", "n", "p", "c", "d", "h", "f"]
        var list: Set<String> = []
        for p in prefixes { for b in base { list.insert(p + b) } }
        list.formUnion(["min", "h", "ms", "°C", "℃", "K", "%", "ppm", "rpm", "Hz", "kHz", "MHz", "GHz", "THz", "Mbps", "Gbps",
                        "kB", "MB", "GB", "TB", "KiB", "MiB", "GiB", "TiB", "px", "pt", "wt%", "mol/L", "m/s", "km/h", "m/s^2",
                        "mg/L", "g/mol", "cm^2", "cm^3", "m^2", "m^3", "mm^2", "nm", "µm", "μm", "Å", "kcal", "cal", "atm", "bar",
                        "mbar", "Torr", "FLOPS", "TFLOPS", "GFLOPS", "fps", "dpi", "ha", "yr", "d"])
        // 1文字で誤りやすいもの（a、d、h 単独）は、ほかの語の頭と取り違えないよう後で境界を見る。
        return list.sorted { $0.count > $1.count }
    }()

    /// 数値と単位の間の空白をそろえる。`10mm` → `10 mm`、LaTeX なら `10\,\mathrm{mm}`。
    public static func units(_ s: String, style: UnitStyle) -> String {
        let chars = Array(s)
        var out = ""
        out.reserveCapacity(s.utf8.count + 8)
        var i = 0
        while i < chars.count {
            // 数値を読む（直前が英字や数字の続きなら数値の頭ではない）
            if chars[i].isASCII, chars[i].isNumber, i == 0 || !(chars[i - 1].isLetter || chars[i - 1].isNumber || chars[i - 1] == "." || chars[i - 1] == "_" || chars[i - 1] == "^") {
                var j = i
                while j < chars.count, chars[j].isASCII && (chars[j].isNumber || chars[j] == "." || chars[j] == ",") { j += 1 }
                // 末尾の . や , は文の記号
                while j > i, chars[j - 1] == "." || chars[j - 1] == "," { j -= 1 }
                let number = String(chars[i..<j])
                var k = j
                while k < chars.count, chars[k] == " " || chars[k] == "\u{00A0}" || chars[k] == "\u{2009}" { k += 1 }
                if let unit = matchUnit(chars, at: k), !followsReferenceWord(chars, numberStart: i) {
                    let end = k + unit.count
                    out += format(number: number, unit: unit, style: style)
                    i = end
                    continue
                }
                out += number
                i = j
                continue
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }

    /// 「Figure 3 A」「表 2 B」のような番号は単位と見なさない。
    static let referenceWords: Set<String> = ["fig", "figure", "figs", "table", "tab", "section", "sec", "eq", "eqs", "equation",
                                              "chapter", "ch", "step", "case", "part", "appendix", "algorithm", "line", "page", "p", "pp",
                                              "no", "vol", "図", "表", "式", "章", "節"]

    static func followsReferenceWord(_ chars: [Character], numberStart: Int) -> Bool {
        var j = numberStart - 1
        while j >= 0, chars[j] == " " || chars[j] == "." || chars[j] == "~" { j -= 1 }
        var word = ""
        while j >= 0, chars[j].isLetter { word.insert(chars[j], at: word.startIndex); j -= 1 }
        if referenceWords.contains(word.lowercased()) { return true }
        if let last = word.last, ["図", "表", "式", "章", "節"].contains(String(last)) { return true }
        return false
    }

    static func matchUnit(_ chars: [Character], at k: Int) -> String? {
        guard k < chars.count else { return nil }
        for u in units {
            let uc = Array(u)
            guard k + uc.count <= chars.count, Array(chars[k..<(k + uc.count)]) == uc else { continue }
            let after = k + uc.count < chars.count ? chars[k + uc.count] : nil
            // 単位のあとに英字が続くなら単語の一部（"10 apples" の a など）
            if let after, after.isLetter, after.isASCII { continue }
            if let after, after.isNumber, !u.hasSuffix("^") { continue }
            return u
        }
        return nil
    }

    static func format(number: String, unit: String, style: UnitStyle) -> String {
        switch style {
        case .space:
            return unit == "%" || unit == "°C" || unit == "℃" ? number + unit : number + " " + unit
        case .latex:
            let u = latexUnit(unit)
            if unit == "%" { return number + "\\%" }
            return number + "\\," + u
        case .siunitx:
            return "\\qty{\(number)}{\(siUnit(unit))}"
        }
    }

    static func latexUnit(_ unit: String) -> String {
        var u = unit.replacingOccurrences(of: "µ", with: "\\mu ").replacingOccurrences(of: "μ", with: "\\mu ")
            .replacingOccurrences(of: "Ω", with: "\\Omega").replacingOccurrences(of: "Å", with: "\\AA")
        if unit == "°C" || unit == "℃" { return "^\\circ\\mathrm{C}" }
        if u.contains("\\") {
            u = u.replacingOccurrences(of: "\\mu ", with: "\\mu\\mathrm{")
            return u.hasPrefix("\\mu\\mathrm{") ? u + "}" : "\\mathrm{\(u)}"
        }
        if let caret = u.firstIndex(of: "^") {
            return "\\mathrm{\(u[..<caret])}" + u[caret...]
        }
        return "\\mathrm{\(u)}"
    }

    static func siUnit(_ unit: String) -> String {
        switch unit {
        case "°C", "℃": return "\\degreeCelsius"
        case "%": return "\\percent"
        default: return unit.replacingOccurrences(of: "µ", with: "\\micro ").replacingOccurrences(of: "μ", with: "\\micro ")
                .replacingOccurrences(of: "Ω", with: "\\ohm").trimmingCharacters(in: .whitespaces)
        }
    }
}
