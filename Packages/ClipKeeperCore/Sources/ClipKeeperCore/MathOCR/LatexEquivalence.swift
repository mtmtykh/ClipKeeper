import Foundation

/// 数式の答え合わせで、意味が同じ書き方を同じと見なすための比べ方。
public enum LatexEquivalence {
    /// 比べるための形にそろえる。
    /// - 空白、細い空白（\, など）、波かっこを無視する
    /// - \leq と \le、\| と ||、\mid と | などを同じにする
    /// - 上付きと下付きの順（x^{a}_{b} と x_{b}^{a}）を、下付きが先の形にそろえる
    public static func key(_ s: String) -> String {
        var t = s
        for (a, b) in [("\\lVert", "||"), ("\\rVert", "||"), ("\\Vert", "||"), ("\\|", "||"),
                       ("\\leq", "\\le"), ("\\geq", "\\ge"), ("\\neq", "\\ne"), ("\\mid", "|"),
                       ("\\left", ""), ("\\right", ""), ("\\lvert", "|"), ("\\rvert", "|"), ("\\vert", "|")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        for sp in ["\\,", "\\;", "\\:", "\\!", "\\ ", "\\quad", "\\qquad"] { t = t.replacingOccurrences(of: sp, with: "") }
        t = t.filter { !$0.isWhitespace }
        // ^A_B → _B^A（A と B は {…} か1文字か \命令）
        let atom = #"(\{[^{}]*\}|\\[A-Za-z]+|[^{}\\_^])"#
        if let re = try? NSRegularExpression(pattern: #"\^"# + atom + "_" + atom) {
            t = re.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: "_$2^$1")
        }
        return t.filter { $0 != "{" && $0 != "}" }
    }

    public static func same(_ a: String, _ b: String) -> Bool { key(a) == key(b) }
}
