import Foundation

/// API キー、秘密鍵、カード番号らしい文字を見分ける（履歴に残さないため）。
/// 誤って普通の文を落とさないよう、形がはっきりしたものだけを見る。
public enum SecretDetector {
    public enum Kind: String, Sendable, CaseIterable {
        case googleAPIKey, openAIKey, anthropicKey, githubToken, awsAccessKey, slackToken, stripeKey, privateKey, jwt, cardNumber
    }

    private static let patterns: [(Kind, NSRegularExpression)] = {
        let list: [(Kind, String)] = [
            (.googleAPIKey, #"\bAIza[0-9A-Za-z_\-]{35}\b"#),
            (.anthropicKey, #"\bsk-ant-[A-Za-z0-9_\-]{20,}"#),
            (.openAIKey, #"\bsk-(?:proj-)?[A-Za-z0-9_\-]{20,}"#),
            (.githubToken, #"\b(?:gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{40,})\b"#),
            (.awsAccessKey, #"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b"#),
            (.slackToken, #"\bxox[abposr]-[A-Za-z0-9\-]{10,}"#),
            (.stripeKey, #"\b(?:sk|rk)_live_[A-Za-z0-9]{20,}"#),
            (.privateKey, #"-----BEGIN (?:[A-Z]+ )?PRIVATE KEY-----"#),
            (.jwt, #"\beyJ[A-Za-z0-9_\-]{8,}\.eyJ[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}"#),
        ]
        return list.compactMap { kind, p in (try? NSRegularExpression(pattern: p)).map { (kind, $0) } }
    }()

    /// 秘密らしいものが入っていればその種類。長い文書の一部に入っていても見つける。
    public static func detect(_ text: String) -> Kind? {
        guard text.count >= 12 else { return nil }
        // 長すぎる文は先頭だけ見る（速さのため）
        let sample = text.count > 20_000 ? String(text.prefix(20_000)) : text
        let range = NSRange(sample.startIndex..., in: sample)
        for (kind, re) in patterns where re.firstMatch(in: sample, range: range) != nil { return kind }
        if isCardNumber(text) { return .cardNumber }
        return nil
    }

    /// 文全体がカード番号（13〜19 桁、空白とハイフンは可、Luhn の検査に通る）か。
    public static func isCardNumber(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count <= 23, t.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == " " || $0 == "-") }) else { return false }
        let digits = t.compactMap { $0.wholeNumberValue }
        guard (13...19).contains(digits.count), Set(digits).count > 1 else { return false }
        var sum = 0
        for (i, d) in digits.reversed().enumerated() {
            if i % 2 == 1 { let x = d * 2; sum += x > 9 ? x - 9 : x } else { sum += d }
        }
        return sum % 10 == 0
    }
}
