import Foundation

/// DOI と arXiv の番号を文から見つけ、BibTeX を取るための URL を作る。
public enum DOI {
    public enum Reference: Equatable, Sendable {
        case doi(String)
        case arxiv(String)

        /// arXiv は DataCite の DOI（10.48550/arXiv.番号）で BibTeX が取れる。
        public var doi: String {
            switch self {
            case .doi(let d): return d
            case .arxiv(let id): return "10.48550/arXiv.\(id)"
            }
        }
    }

    private static let doiRegex = try! NSRegularExpression(pattern: #"\b(10\.\d{4,9}/[^\s"<>]+)"#, options: [.caseInsensitive])
    private static let arxivRegex = try! NSRegularExpression(
        pattern: #"(?:arxiv(?:\.org/(?:abs|pdf)/|:\s?)|\b)(\d{4}\.\d{4,5})(?:v\d+)?\b"#, options: [.caseInsensitive])
    private static let oldArxivRegex = try! NSRegularExpression(
        pattern: #"arxiv(?:\.org/(?:abs|pdf)/|:\s?)([a-z\-]+(?:\.[A-Z]{2})?/\d{7})"#, options: [.caseInsensitive])

    /// 文の中の DOI と arXiv の番号（出てきた順、重なりは除く）。
    public static func find(in text: String) -> [Reference] {
        var found: [(Int, Reference)] = []
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        for m in doiRegex.matches(in: text, range: range) {
            var d = ns.substring(with: m.range(at: 1))
            // 文末の句読点や括弧を外す
            while let last = d.last, ".,;:)]}>'".contains(last) { d.removeLast() }
            if d.lowercased().hasPrefix("10.48550/arxiv.") {
                found.append((m.range.location, .arxiv(String(d.dropFirst("10.48550/arXiv.".count)))))
            } else {
                found.append((m.range.location, .doi(d)))
            }
        }
        for re in [arxivRegex, oldArxivRegex] {
            for m in re.matches(in: text, range: range) {
                let id = ns.substring(with: m.range(at: 1))
                // DOI の中の数字（10.1234/5678.12345 など）を arXiv と取り違えない
                if found.contains(where: { NSLocationInRange(m.range(at: 1).location, NSRange(location: $0.0, length: 60)) && $0.1.doi.contains(id) }) { continue }
                // arxiv の印がない「1234.56789」は、文全体がそれだけのときに限る
                let marked = ns.substring(with: m.range).lowercased().contains("arxiv")
                if !marked && text.trimmingCharacters(in: .whitespacesAndNewlines) != id { continue }
                found.append((m.range.location, .arxiv(id)))
            }
        }
        var seen = Set<String>()
        return found.sorted { $0.0 < $1.0 }.map(\.1).filter { seen.insert($0.doi.lowercased()).inserted }
    }

    /// doi.org に BibTeX を頼む要求。
    public static func bibtexRequest(for ref: Reference) -> URLRequest {
        let escaped = ref.doi.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ref.doi
        var request = URLRequest(url: URL(string: "https://doi.org/\(escaped)")!, timeoutInterval: 15)
        request.setValue("application/x-bibtex; charset=utf-8", forHTTPHeaderField: "Accept")
        return request
    }

    public enum Failure: Error, Equatable { case notFound, http(Int), notBibTeX }

    /// BibTeX を取ってくる（整形はしない）。
    public static func fetchBibTeX(for ref: Reference, session: URLSession = .shared) async throws -> String {
        let (data, response) = try await session.data(for: bibtexRequest(for: ref))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { throw Failure.notFound }
        guard status == 200 else { throw Failure.http(status) }
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("@") else { throw Failure.notBibTeX }
        return text
    }
}

/// URL を Markdown のリンクにする。
public enum LinkFormat {
    public static func markdown(url: String, title: String?) -> String {
        let t = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "<\(url)>" }
        // [ ] は題名の中で囲みと取り違えるので逃がす
        let escaped = t.replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
        let u = url.replacingOccurrences(of: ")", with: "%29").replacingOccurrences(of: " ", with: "%20")
        return "[\(escaped)](\(u))"
    }
}
