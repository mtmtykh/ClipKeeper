import Foundation

/// 英単語の一覧（macOS に入っている /usr/share/dict/words）。最初に使うときに読み込む。
public final class WordList: @unchecked Sendable {
    public static let shared = WordList(path: "/usr/share/dict/words")

    private let path: String
    private var words: Set<String>?
    private let lock = NSLock()

    public init(path: String) {
        self.path = path
    }

    /// 単語を直接渡す（試験用）。
    public init(words: Set<String>) {
        self.path = ""
        self.words = words
    }

    /// 裏で読み込んでおく。
    public func preload() { _ = set }

    private var set: Set<String> {
        lock.lock(); defer { lock.unlock() }
        if let words { return words }
        var loaded = Set<String>()
        if let data = FileManager.default.contents(atPath: path) {
            loaded.reserveCapacity(240_000)
            data.withUnsafeBytes { raw in
                var start = 0
                let bytes = raw.bindMemory(to: UInt8.self)
                for i in 0...bytes.count {
                    if i == bytes.count || bytes[i] == 10 {
                        if i > start, let s = String(bytes: bytes[start..<i], encoding: .utf8) { loaded.insert(s.lowercased()) }
                        start = i + 1
                    }
                }
            }
        }
        words = loaded
        return loaded
    }

    /// 単語として知っているか（複数形や -ed、-ing などの形も見る）。
    public func contains(_ word: String) -> Bool {
        let w = word.lowercased()
        let s = set
        if s.contains(w) { return true }
        for suffix in ["s", "es", "ed", "d", "ing", "ly", "er", "ers", "est", "al", "ally", "ness", "ment", "ments", "ies", "ied", "ity", "ities", "ations", "ation"] where w.count > suffix.count + 2 && w.hasSuffix(suffix) {
            let stem = String(w.dropLast(suffix.count))
            if s.contains(stem) || s.contains(stem + "e") || s.contains(stem + "y") { return true }
            // running → run
            if let last = stem.last, stem.count > 2, stem.dropLast().last == last, s.contains(String(stem.dropLast())) { return true }
        }
        return false
    }
}
