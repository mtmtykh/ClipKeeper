import Foundation

/// F-02: BibTeX の字句を読み、形をそろえ、引用キーを作る。
public struct BibEntry: Equatable, Sendable {
    public var type: String
    public var key: String
    /// 項目の名前（小文字）と中身（外側の {} や "" を除いたもの）。順番を保つ。
    public var fields: [(name: String, value: String)]

    public init(type: String, key: String, fields: [(name: String, value: String)]) {
        self.type = type; self.key = key; self.fields = fields
    }

    public subscript(name: String) -> String? {
        fields.first { $0.name == name.lowercased() }?.value
    }

    public static func == (a: BibEntry, b: BibEntry) -> Bool {
        a.type == b.type && a.key == b.key && a.fields.map(\.name) == b.fields.map(\.name) && a.fields.map(\.value) == b.fields.map(\.value)
    }
}

public enum BibTeX {
    public enum ParseError: Error, Equatable {
        case unexpectedEnd
        case expected(Character, at: Int)
    }

    /// 文の中の BibTeX の項目をすべて読む（@comment、@preamble、@string は飛ばす）。
    public static func parse(_ text: String) throws -> [BibEntry] {
        var lexer = Lexer(Array(text))
        var entries: [BibEntry] = []
        while let at = lexer.next(of: "@") {
            lexer.i = at + 1
            let type = lexer.identifier().lowercased()
            lexer.skipSpace()
            guard let open = lexer.peek(), open == "{" || open == "(" else { continue }
            let close: Character = open == "{" ? "}" : ")"
            lexer.i += 1
            if ["comment", "preamble", "string"].contains(type) {
                try lexer.skipBalanced(open: open, close: close)
                continue
            }
            lexer.skipSpace()
            let key = lexer.until(set: [",", close]).trimmingCharacters(in: .whitespacesAndNewlines)
            var fields: [(String, String)] = []
            if lexer.peek() == "," { lexer.i += 1 }
            while true {
                lexer.skipSpace()
                guard let c = lexer.peek() else { throw ParseError.unexpectedEnd }
                if c == close { lexer.i += 1; break }
                if c == "," { lexer.i += 1; continue }
                let name = lexer.identifier().lowercased()
                guard !name.isEmpty else { throw ParseError.expected("=", at: lexer.i) }
                lexer.skipSpace()
                guard lexer.peek() == "=" else { throw ParseError.expected("=", at: lexer.i) }
                lexer.i += 1
                let value = try lexer.value(close: close)
                fields.append((name, normalizeSpace(value)))
            }
            entries.append(BibEntry(type: type, key: key, fields: fields))
        }
        return entries
    }

    static func normalizeSpace(_ s: String) -> String {
        s.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\r" }).joined(separator: " ")
    }

    // MARK: - 形をそろえる

    public struct Options: Codable, Equatable, Sendable {
        /// 消す項目。
        public var removeFields: [String] = ["abstract", "url", "file", "keywords", "urldate", "note", "annote", "mendeley-groups", "mendeley-tags", "language", "copyright", "eprint", "archiveprefix", "primaryclass"]
        /// 引用キーの形。[auth] 筆頭著者の姓、[Auth] 先頭大文字、[year]、[title] 題名の最初の実のある語、[Title]、[shorttitle] 題名の最初の3語。
        public var keyPattern = "[auth][year][title]"
        /// キーを作り直すか。
        public var regenerateKey = true
        public init() {}
    }

    public static func normalize(_ text: String, options: Options = Options()) throws -> String {
        let entries = try parse(text)
        guard !entries.isEmpty else { return text }
        var used: Set<String> = []
        return entries.map { e in
            var entry = e
            entry.fields.removeAll { options.removeFields.map { $0.lowercased() }.contains($0.name) }
            if options.regenerateKey {
                var key = citeKey(for: entry, pattern: options.keyPattern)
                if key.isEmpty { key = entry.key }
                var unique = key
                var suffix = UnicodeScalar("a").value
                while used.contains(unique) { unique = key + String(UnicodeScalar(suffix)!); suffix += 1 }
                used.insert(unique)
                entry.key = unique
            }
            return format(entry)
        }.joined(separator: "\n\n")
    }

    public static func format(_ e: BibEntry) -> String {
        let width = e.fields.map(\.name.count).max() ?? 0
        var lines = ["@\(e.type){\(e.key),"]
        for (idx, f) in e.fields.enumerated() {
            let pad = String(repeating: " ", count: width - f.name.count)
            let value = f.value.allSatisfy(\.isNumber) && !f.value.isEmpty ? f.value : "{\(f.value)}"
            lines.append("  \(f.name)\(pad) = \(value)" + (idx == e.fields.count - 1 ? "" : ","))
        }
        lines.append("}")
        return lines.joined(separator: "\n")
    }

    // MARK: - 引用キー

    static let stopWords: Set<String> = ["a", "an", "the", "on", "of", "in", "for", "and", "to", "with", "towards", "toward", "via", "from", "by", "at", "is", "are", "do", "does"]

    public static func citeKey(for e: BibEntry, pattern: String) -> String {
        let auth = firstAuthorLastName(e["author"] ?? e["editor"] ?? "")
        let year = e["year"].map { String($0.filter(\.isNumber).prefix(4)) } ?? e["date"].map { String($0.prefix(4)) } ?? ""
        let titleWords = plainWords(e["title"] ?? "")
        let first = titleWords.first { !stopWords.contains($0.lowercased()) } ?? titleWords.first ?? ""
        let short = titleWords.filter { !stopWords.contains($0.lowercased()) }.prefix(3).map(capitalized).joined()
        var key = pattern
        key = key.replacingOccurrences(of: "[auth]", with: asciiKey(auth).lowercased())
        key = key.replacingOccurrences(of: "[Auth]", with: capitalized(asciiKey(auth)))
        key = key.replacingOccurrences(of: "[year]", with: year)
        key = key.replacingOccurrences(of: "[title]", with: asciiKey(first).lowercased())
        key = key.replacingOccurrences(of: "[Title]", with: capitalized(asciiKey(first)))
        key = key.replacingOccurrences(of: "[shorttitle]", with: asciiKey(short))
        return key
    }

    static func capitalized(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst().lowercased() }

    /// 「Last, First and ...」「First Last and ...」のどちらでも筆頭著者の姓を返す。
    public static func firstAuthorLastName(_ authors: String) -> String {
        let first = authors.components(separatedBy: " and ").first?.trimmingCharacters(in: .whitespaces) ?? ""
        let cleaned = stripBraces(first)
        if let comma = cleaned.firstIndex(of: ",") {
            return String(cleaned[..<comma]).trimmingCharacters(in: .whitespaces).split(separator: " ").last.map(String.init) ?? ""
        }
        // 日本語の名前（空白なし）は全体
        let parts = cleaned.split(separator: " ")
        return parts.last.map(String.init) ?? cleaned
    }

    static func plainWords(_ s: String) -> [String] {
        stripBraces(s).split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map(String.init)
    }

    static func stripBraces(_ s: String) -> String {
        var out = ""
        var chars = Array(s)[...]
        while let c = chars.popFirst() {
            if c == "{" || c == "}" { continue }
            if c == "\\" {
                // \"o \'e \v{c} などのアクセントは文字だけ残す
                if let n = chars.first, !n.isLetter { chars.removeFirst(); continue }
                while let n = chars.first, n.isLetter { chars.removeFirst() }
                if chars.first == " " { chars.removeFirst() }
                continue
            }
            out.append(c)
        }
        return out
    }

    /// キーに使える文字だけにする（アクセントを落とす）。
    static func asciiKey(_ s: String) -> String {
        let folded = s.applyingTransform(.stripDiacritics, reverse: false) ?? s
        let ascii = folded.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return ascii.isEmpty ? s.filter { $0.isLetter || $0.isNumber } : ascii
    }

    // MARK: - 本文の「著者 (年)」から \cite を探す

    public struct CiteCandidate: Equatable, Sendable {
        public var key: String
        public var author: String
        public var year: String
        public var title: String
    }

    /// 「Smith (2020)」「Smith et al., 2020」「Smith and Lee (2019)」「(Smith, 2020)」「田中 (2021)」を見つける。
    public static func citations(in text: String) -> [(author: String, year: String)] {
        let pattern = #"([\p{Lu}][\p{L}'’\-]+|[\p{Han}\p{Katakana}]{1,6})(?:\s+(?:et\s+al\.?|and\s+[\p{Lu}][\p{L}'’\-]+|&\s+[\p{Lu}][\p{L}'’\-]+)|\s*(?:ら|他|ほか))?,?\s*\(?((?:19|20)\d{2})[a-z]?\)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
            (ns.substring(with: $0.range(at: 1)), ns.substring(with: $0.range(at: 2)))
        }
    }

    /// .bib の項目から、本文の「著者 (年)」に合うものを探す。
    public static func findCitations(in text: String, library: [BibEntry]) -> [CiteCandidate] {
        var out: [CiteCandidate] = []
        for (author, year) in citations(in: text) {
            for e in library {
                let last = firstAuthorLastName(e["author"] ?? "")
                let y = e["year"].map { String($0.filter(\.isNumber).prefix(4)) } ?? ""
                if y == year && (asciiKey(last).lowercased() == asciiKey(author).lowercased() || last == author) {
                    let c = CiteCandidate(key: e.key, author: last, year: y, title: stripBraces(e["title"] ?? ""))
                    if !out.contains(c) { out.append(c) }
                }
            }
        }
        return out
    }

    public static func citeCommand(_ keys: [String], command: String = "cite") -> String {
        "\\\(command){\(keys.joined(separator: ","))}"
    }

    // MARK: - 字句

    struct Lexer {
        let c: [Character]
        var i = 0
        init(_ c: [Character]) { self.c = c }

        func peek() -> Character? { i < c.count ? c[i] : nil }

        func next(of ch: Character) -> Int? {
            var k = i
            while k < c.count { if c[k] == ch { return k }; k += 1 }
            return nil
        }

        mutating func skipSpace() { while i < c.count, c[i].isWhitespace { i += 1 } }

        mutating func identifier() -> String {
            skipSpace()
            var s = ""
            while i < c.count, c[i].isLetter || c[i].isNumber || "_-:.+".contains(c[i]) { s.append(c[i]); i += 1 }
            return s
        }

        mutating func until(set: Set<Character>) -> String {
            var s = ""
            while i < c.count, !set.contains(c[i]) { s.append(c[i]); i += 1 }
            return s
        }

        mutating func skipBalanced(open: Character, close: Character) throws {
            var depth = 1
            while i < c.count {
                if c[i] == open { depth += 1 }
                if c[i] == close { depth -= 1; if depth == 0 { i += 1; return } }
                i += 1
            }
            throw ParseError.unexpectedEnd
        }

        /// 値: {…}（入れ子あり）、"…"、数、名前。# でつなげられる。
        mutating func value(close: Character) throws -> String {
            var parts: [String] = []
            while true {
                skipSpace()
                guard let ch = peek() else { throw ParseError.unexpectedEnd }
                if ch == "{" {
                    i += 1
                    var depth = 1
                    var s = ""
                    while i < c.count {
                        let x = c[i]
                        if x == "{" { depth += 1 }
                        if x == "}" { depth -= 1; if depth == 0 { break } }
                        s.append(x); i += 1
                    }
                    guard i < c.count else { throw ParseError.unexpectedEnd }
                    i += 1
                    parts.append(s)
                } else if ch == "\"" {
                    i += 1
                    var depth = 0
                    var s = ""
                    while i < c.count {
                        let x = c[i]
                        if x == "{" { depth += 1 }
                        if x == "}" { depth -= 1 }
                        if x == "\"" && depth == 0 { break }
                        s.append(x); i += 1
                    }
                    guard i < c.count else { throw ParseError.unexpectedEnd }
                    i += 1
                    parts.append(s)
                } else {
                    var s = ""
                    while i < c.count, !c[i].isWhitespace, c[i] != ",", c[i] != close, c[i] != "#" { s.append(c[i]); i += 1 }
                    parts.append(s)
                }
                skipSpace()
                if peek() == "#" { i += 1; continue }
                return parts.joined()
            }
        }
    }

    /// 文が BibTeX の項目らしいか。
    public static func looksLikeBibTeX(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasPrefix("@") && t.contains("{") && t.contains("=")
    }
}
