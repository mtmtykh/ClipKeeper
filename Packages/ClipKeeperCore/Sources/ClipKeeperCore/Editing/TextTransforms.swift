import Foundation

/// 編集画面の文の整形。
public enum TextTransforms {
    /// 前後の空白と改行を除く。
    public static func trim(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 改行をまとめて除く。英数字どうしの間なら空白を1つ入れ、日本語の間はそのままつなげる。
    public static func removeNewlines(_ s: String) -> String {
        var out = ""
        let lines = s.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        for line in lines {
            if let last = out.last, let first = line.first, last.isASCIIWordish && first.isASCIIWordish {
                out.append(" ")
            }
            out += line
        }
        return out
    }

    /// 全角の英数字・記号・空白を半角にする（カタカナはそのまま）。
    public static func toHalfwidth(_ s: String) -> String {
        var out = ""
        for scalar in s.unicodeScalars {
            switch scalar.value {
            case 0xFF01...0xFF5E: out.unicodeScalars.append(Unicode.Scalar(scalar.value - 0xFEE0)!)
            case 0x3000: out.append(" ")
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    /// 半角の英数字・記号・空白を全角にし、半角カタカナも全角にする。
    public static func toFullwidth(_ s: String) -> String {
        var out = ""
        for scalar in s.unicodeScalars {
            switch scalar.value {
            case 0x21...0x7E: out.unicodeScalars.append(Unicode.Scalar(scalar.value + 0xFEE0)!)
            case 0x20: out.append("\u{3000}")
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out.applyingTransform(.fullwidthToHalfwidth, reverse: true) ?? out
    }
}

private extension Character {
    var isASCIIWordish: Bool { isASCII && (isLetter || isNumber || isPunctuation) }
}
