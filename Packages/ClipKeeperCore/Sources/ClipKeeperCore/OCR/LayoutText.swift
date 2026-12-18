import Foundation
import CoreGraphics

/// 読み取った1行と、その位置（画像の大きさを 1 とした割合。原点は左下）。
public struct OCRLine: Equatable, Sendable {
    public var text: String
    public var box: CGRect
    public init(text: String, box: CGRect) {
        self.text = text
        self.box = box
    }
}

/// 読み取った行の位置から段落を見分け、文を組み立てる。
///
/// 見た目の行の終わりは段落の終わりとは限らないので、次のどれかに当たるときだけ段落を分ける。
/// - 前の行が右端まで届かずに終わっている（段落の最後の行）
/// - この行が字下げされている（日本語の段落の始まり）
/// - 行の間がほかより広く空いている
/// - 文字の高さがほかと違う（見出し）
/// それ以外の行はつなげる（日本語どうしは空白なし、英語は空白1つ、行末のハイフンも直す）。
public enum LayoutText {
    public static func compose(_ lines: [OCRLine], words: WordList = .shared) -> String {
        let rows = mergeRows(lines)
        guard !rows.isEmpty else { return "" }
        let heights = rows.map(\.box.height).sorted()
        let h = heights[heights.count / 2]
        let left = percentile(rows.map(\.box.minX), 0.1)
        let right = percentile(rows.map(\.box.maxX), 0.9)
        let gaps = zip(rows, rows.dropFirst()).map { $0.box.minY - $1.box.maxY }
        let typicalGap = gaps.isEmpty ? 0 : gaps.sorted()[(gaps.count - 1) / 2]

        var paragraphs: [[String]] = [[rows[0].text]]
        for (prev, cur) in zip(rows, rows.dropFirst()) {
            let heading = abs(cur.box.height - h) > 0.3 * h || abs(prev.box.height - h) > 0.3 * h
            let gap = prev.box.minY - cur.box.maxY
            let wideGap = gap > typicalGap + 0.5 * h
            let prevShort = prev.box.maxX < right - 1.5 * h
            let indented = cur.box.minX > left + 0.5 * h
            if heading || wideGap || prevShort || indented {
                paragraphs.append([cur.text])
            } else {
                paragraphs[paragraphs.count - 1].append(cur.text)
            }
        }
        return paragraphs
            .map { PDFTextRepair.joinLines($0, words: words) }
            .joined(separator: "\n")
    }

    /// 同じ高さに並んだ切れ端（数式の前後で分かれたものなど）を1行にまとめ、上から順に並べる。
    static func mergeRows(_ lines: [OCRLine]) -> [OCRLine] {
        var rows: [[OCRLine]] = []
        for line in lines.sorted(by: { $0.box.midY > $1.box.midY }) where !line.text.trimmingCharacters(in: .whitespaces).isEmpty {
            if let i = rows.firstIndex(where: { row in
                let r = row.reduce(row[0].box) { $0.union($1.box) }
                let overlap = min(r.maxY, line.box.maxY) - max(r.minY, line.box.minY)
                return overlap > 0.5 * min(r.height, line.box.height)
            }) {
                rows[i].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { row in
            let sorted = row.sorted { $0.box.minX < $1.box.minX }
            let box = sorted.dropFirst().reduce(sorted[0].box) { $0.union($1.box) }
            let text = PDFTextRepair.removeSpacesBetweenCJK(sorted.map { $0.text.trimmingCharacters(in: .whitespaces) }.joined(separator: " "))
            return OCRLine(text: text, box: box)
        }
        .sorted { $0.box.maxY > $1.box.maxY }
    }

    static func percentile(_ values: [CGFloat], _ p: Double) -> CGFloat {
        let s = values.sorted()
        return s[min(s.count - 1, max(0, Int(Double(s.count - 1) * p)))]
    }
}
