import Foundation

/// ページの頭から説明を取り出す。
public enum HTMLMeta {
    public static func description(in html: String) -> String? {
        let pattern = #"<meta\s+[^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = html as NSString
        var best: String?
        for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let tag = ns.substring(with: match.range)
            let lower = tag.lowercased()
            let isDesc = lower.contains("name=\"description\"") || lower.contains("name='description'")
            let isOG = lower.contains("property=\"og:description\"") || lower.contains("property='og:description'")
            guard isDesc || isOG, let content = attribute("content", in: tag) else { continue }
            let text = decodeEntities(content).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if isDesc { return text }
            best = best ?? text
        }
        return best
    }

    static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = name + #"\s*=\s*("([^"]*)"|'([^']*)')"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = regex.firstMatch(in: tag, range: NSRange(location: 0, length: (tag as NSString).length)) else { return nil }
        for i in [2, 3] where m.range(at: i).location != NSNotFound {
            return (tag as NSString).substring(with: m.range(at: i))
        }
        return nil
    }

    static func decodeEntities(_ s: String) -> String {
        var out = s
        for (k, v) in ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&nbsp;": " "] {
            out = out.replacingOccurrences(of: k, with: v)
        }
        return out
    }
}
