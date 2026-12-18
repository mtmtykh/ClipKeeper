import Foundation
import CoreGraphics

/// 試験用の大量の履歴を作る。毎回同じ内容になるよう乱数の種を固定する。
public struct TestDataGenerator {
    struct SplitMix64: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    static let japaneseWords = [
        "会議", "資料", "確認", "お願い", "よろしく", "東京", "大阪", "明日", "今日", "予定", "請求書", "見積もり",
        "プロジェクト", "スケジュール", "クリップボード", "検索", "設定", "画面", "表示", "保存", "削除", "変更",
        "ありがとうございます", "お疲れさまです", "了解しました", "対応", "修正", "報告", "連絡", "相談",
        "データベース", "パスワード", "アカウント", "メール", "電話", "住所", "郵便番号", "株式会社", "担当",
        "新しい", "古い", "大きい", "小さい", "速い", "軽い", "こわれにくい", "日本語", "英語", "漢字",
    ]
    static let englishWords = [
        "the", "quick", "brown", "fox", "jumps", "over", "lazy", "dog", "swift", "apple", "clipboard", "manager",
        "search", "index", "database", "performance", "memory", "panel", "settings", "keyboard", "shortcut",
        "function", "return", "let", "var", "struct", "class", "import", "error", "value", "string", "number",
    ]
    static let apps: [(String, String)] = [
        ("com.apple.Safari", "Safari"), ("com.google.Chrome", "Google Chrome"), ("com.apple.dt.Xcode", "Xcode"),
        ("com.microsoft.VSCode", "Visual Studio Code"), ("com.apple.mail", "メール"), ("com.tinyspeck.slackmacgap", "Slack"),
        ("com.apple.Notes", "メモ"), ("com.apple.Terminal", "ターミナル"), ("com.apple.finder", "Finder"),
    ]

    public let count: Int
    public let imageEvery: Int
    var rng: SplitMix64

    public init(count: Int, seed: UInt64 = 42, imageEvery: Int = 100) {
        self.count = count
        self.imageEvery = imageEvery
        self.rng = SplitMix64(state: seed)
    }

    /// 試験データを作って保存する。日時は直近 `spanDays` 日に散らす。
    public mutating func populate(_ store: ClipStore, now: Date = Date(), spanDays: Double = 25,
                                  progress: ((Int) -> Void)? = nil) throws {
        let batchSize = 5_000
        var batch: [ClipItem] = []
        batch.reserveCapacity(batchSize)
        let images = try makeImages(store: store, count: max(1, count / imageEvery))
        var imageIndex = 0
        for i in 0..<count {
            let date = now.addingTimeInterval(-spanDays * 86_400 * Double(count - i) / Double(count))
            let app = Self.apps[Int.random(in: 0..<Self.apps.count, using: &rng)]
            let capture: ClipCapture
            var imagePath: String?
            if i % imageEvery == imageEvery - 1, !images.isEmpty {
                let img = images[imageIndex % images.count]
                imageIndex += 1
                capture = ClipCapture(kind: .image, text: "", searchText: "", richData: nil, richType: nil, imageData: nil,
                                      thumbnail: img.thumb, imageWidth: 64, imageHeight: 64, fileSize: Int64(img.size),
                                      charCount: 0, contentHash: "image:test-\(i)")
                imagePath = img.name
            } else {
                capture = makeCapture(i)
            }
            batch.append(ClipItem(
                id: nil, kind: capture.kind, text: capture.text, searchText: capture.searchText, richData: nil, richType: nil,
                contentHash: capture.contentHash + "#\(i)", charCount: capture.charCount, sourceBundleID: app.0, sourceName: app.1,
                createdAt: date, updatedAt: date, isPinned: false, pinOrder: nil, imagePath: imagePath,
                thumbnail: capture.thumbnail, imageWidth: capture.imageWidth, imageHeight: capture.imageHeight,
                fileSize: capture.fileSize, isTemporary: false))
            if batch.count == batchSize {
                try store.insertBulk(batch)
                batch.removeAll(keepingCapacity: true)
                progress?(i + 1)
            }
        }
        if !batch.isEmpty { try store.insertBulk(batch) }
        progress?(count)
    }

    mutating func makeCapture(_ i: Int) -> ClipCapture {
        let roll = Int.random(in: 0..<100, using: &rng)
        switch roll {
        case 0..<8:
            return .url("https://example.com/\(word(english: true))/\(i)?q=\(word(english: true))")
        case 8..<11:
            return .color(String(format: "#%06X", Int.random(in: 0...0xFFFFFF, using: &rng)))
        case 11..<14:
            return .files([URL(fileURLWithPath: "/Users/test/Documents/\(word(english: false))_\(i).pdf")])
        default:
            // 文の長さは短いものが多く、まれに長い。
            let lengthRoll = Int.random(in: 0..<100, using: &rng)
            let words = lengthRoll < 70 ? Int.random(in: 2...20, using: &rng)
                : lengthRoll < 97 ? Int.random(in: 20...200, using: &rng)
                : Int.random(in: 500...2000, using: &rng)
            let english = Int.random(in: 0..<3, using: &rng) == 0
            var parts: [String] = []
            parts.reserveCapacity(words)
            for _ in 0..<words { parts.append(word(english: english)) }
            return .text(parts.joined(separator: english ? " " : "") + " #\(i)")
        }
    }

    mutating func word(english: Bool) -> String {
        let list = english ? Self.englishWords : Self.japaneseWords
        return list[Int.random(in: 0..<list.count, using: &rng)]
    }

    func makeImages(store: ClipStore, count: Int) throws -> [(name: String, thumb: Data, size: Int)] {
        let distinct = min(count, 20)
        var result: [(String, Data, Int)] = []
        for n in 0..<distinct {
            guard let ctx = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            ctx.setFillColor(CGColor(red: Double(n) / 20, green: 0.5, blue: 1 - Double(n) / 20, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            guard let image = ctx.makeImage(), let png = ImageTools.encodePNG(image) else { continue }
            let name = "test-\(n).png"
            try png.write(to: store.imagesDirectory.appendingPathComponent(name))
            result.append((name, png, png.count))
        }
        return result
    }
}
