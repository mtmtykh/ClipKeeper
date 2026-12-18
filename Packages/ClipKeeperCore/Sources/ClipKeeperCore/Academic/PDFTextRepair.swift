import Foundation

/// F-01: PDF からコピーした文の、行末のハイフンと不要な改行を直す。
public enum PDFTextRepair {
    /// ハイフンを残す前の部分（self-attention、well-known など）。
    static let keepHyphenPrefixes: Set<String> = ["self", "well", "co", "non", "state", "cross", "high", "low", "long", "short", "data", "end", "real", "x", "e"]

    public static func repair(_ input: String, words: WordList = .shared) -> String {
        let normalized = input.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        // 空の行で段落を分け、段落ごとに直す。
        let paragraphs = normalized.components(separatedBy: "\n")
            .split(whereSeparator: { $0.trimmingCharacters(in: .whitespaces).isEmpty })
            .map { joinLines(Array($0), words: words) }
        return paragraphs.joined(separator: "\n\n")
    }

    static func joinLines(_ lines: [String], words: WordList) -> String {
        var out = ""
        out.reserveCapacity(lines.reduce(0) { $0 + $1.utf8.count + 1 })
        var prev: Substring? = nil   // 直前の行（ハイフンの判定に使う）
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard let first = line.first else { continue }
            guard let p = prev, let last = p.last else { out += line; prev = Substring(line); continue }
            defer { prev = Substring(line) }
            // 行末のハイフン
            if last == "-", !p.hasSuffix("--"), let before = p.dropLast().last, before.isASCII, before.isLetter || before.isNumber,
               first.isASCII, first.isLetter || first.isNumber {
                let headSub = p.dropLast()
                let head = trailingWord(of: headSub)
                let tail = leadingWord(of: line)
                let beforeHead = headSub.dropLast(head.count).last
                if beforeHead != "-" && shouldJoinHyphenated(head: head, tail: tail, words: words) {
                    out.removeLast()
                }
                out += line
                continue
            }
            // 日本語どうし、または「。」「、」「）」などのあとは空白なしでつなぐ
            if isCJKPunctuationOrClose(last) || ((isCJK(last)) && (isCJK(first) || isCJKPunctuationOrOpen(first))) {
                out += line
            } else {
                out += " "
                out += line
            }
        }
        return removeSpacesBetweenCJK(out)
    }

    static func shouldJoinHyphenated(head: String, tail: String, words: WordList) -> Bool {
        guard let first = tail.first else { return false }
        if first.isUppercase || first.isNumber { return false }
        if keepHyphenPrefixes.contains(head.lowercased()) { return false }
        let joined = head + tail
        if words.contains(joined) { return true }
        if words.contains(head) && words.contains(tail) && head.count > 1 && tail.count > 3 { return false }
        return true
    }

    static func trailingWord(of s: Substring) -> String {
        var start = s.endIndex
        while start > s.startIndex {
            let prev = s.index(before: start)
            guard s[prev].isLetter else { break }
            start = prev
        }
        return String(s[start...])
    }

    static func leadingWord(of s: String) -> String {
        String(s.prefix { $0.isLetter })
    }

    /// 日本語の文字の間に入った空白を除く（英単語の間の空白は残す）。
    public static func removeSpacesBetweenCJK(_ s: String) -> String {
        guard s.contains(" ") || s.contains("\u{3000}") else { return s }
        let chars = Array(s)
        var out = ""
        out.reserveCapacity(s.utf8.count)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == " " || c == "\u{3000}" {
                var j = i
                while j < chars.count && (chars[j] == " " || chars[j] == "\u{3000}") { j += 1 }
                let prev = out.last, next = j < chars.count ? chars[j] : nil
                if let prev, let next, (isCJK(prev) || isCJKPunctuationOrClose(prev)) && (isCJK(next) || isCJKPunctuationOrOpen(next)) {
                    i = j
                    continue
                }
                out.append(contentsOf: chars[i..<j])
                i = j
                continue
            }
            out.append(c)
            i += 1
        }
        return out
    }

    static func isCJK(_ c: Character) -> Bool {
        guard let v = c.unicodeScalars.first?.value else { return false }
        return (0x3040...0x30FF).contains(v) || (0x3400...0x4DBF).contains(v) || (0x4E00...0x9FFF).contains(v)
            || (0xF900...0xFAFF).contains(v) || (0xFF66...0xFF9F).contains(v) || v == 0x30FC || v == 0x3005
    }

    static func isCJKPunctuationOrClose(_ c: Character) -> Bool {
        "、。，．！？：；）」』】〕〉》”’・…".contains(c)
    }

    static func isCJKPunctuationOrOpen(_ c: Character) -> Bool {
        "、。，．！？：；（「『【〔〈《“‘・…".contains(c)
    }
}
