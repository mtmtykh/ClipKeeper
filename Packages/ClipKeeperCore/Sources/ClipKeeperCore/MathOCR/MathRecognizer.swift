import Foundation
import CoreGraphics

/// F-06: 数式の画像から LaTeX を作る。学習した模型は使わず、画像処理と字形の見本合わせだけで行う。
///
/// 1. 白黒にし、つながったインクのまとまりに分ける。
/// 2. 分数の線と根号を見つけ、上下・内側に分けて、それぞれを読み直す。
/// 3. 残りは左から並べ、字形の見本と比べて文字を決め、文字の大きさと高さから上付き・下付きを見分ける。
public enum MathRecognizer {
    public struct Result: Equatable, Sendable {
        public var latex: String
        public var unicode: String
        /// 0〜1。見本との似かたの平均。
        public var confidence: Double

        public init(latex: String, unicode: String, confidence: Double) {
            self.latex = latex; self.unicode = unicode; self.confidence = confidence
        }
    }

    public static func preload() { GlyphTemplates.shared.preload() }

    public static func recognize(_ image: CGImage) -> Result? {
        guard var ink = InkImage(image) else { return nil }
        var upscaled = 1.0
        var blobs = ink.blobs()
        guard !blobs.isEmpty else { return nil }
        // 文字の高さがおよそ 32 画素になるよう大きくしてから読み直す（画面の小さな文字に強くする）
        let normal = blobs.filter { Double($0.height) > Double($0.width) * 0.22 && $0.pixels.count > 4 }.map(\.height).sorted()
        let refH = Double(normal.isEmpty ? 20 : normal[normal.count / 2])
        if refH < 26 {
            let factor = min(4.0, 32.0 / max(refH, 4))
            if let big = ImageEditing.resize(image, width: Int(Double(image.width) * factor), height: Int(Double(image.height) * factor)),
               let ink2 = InkImage(big) {
                ink = ink2
                upscaled = factor
                blobs = ink.blobs(minPixels: Int(factor * factor) + 1)
            }
        }
        var parser = LayoutParser(ink: ink, blobs: blobs)
        parser.useLowRes = upscaled >= 3.0
        let latex = parser.parseAll()
        guard !latex.isEmpty else { return nil }
        let tidy = Postprocess.tidy(latex)
        return Result(latex: tidy, unicode: MathSymbols.toUnicode(tidy), confidence: parser.meanScore)
    }

    static func upscale(_ image: CGImage, factor: Int) -> CGImage? {
        ImageEditing.resize(image, width: image.width * factor, height: image.height * factor)
    }
}

/// まとまりを、分数・根号・並びに分けて読む。
struct LayoutParser {
    let ink: InkImage
    var clusters: [Cluster] = []
    var refH: Double = 1
    var scores: [Double] = []
    var useLowRes = false

    struct Cluster {
        var minX: Int, minY: Int, maxX: Int, maxY: Int
        var pixels: [(Int, Int)]
        var isFractionBar = false
        var isSqrt = false
        var parts = 1
        var width: Int { maxX - minX + 1 }
        var height: Int { maxY - minY + 1 }
        var midX: Double { Double(minX + maxX) / 2 }
        var midY: Double { Double(minY + maxY) / 2 }
        var isBarLike: Bool { Double(height) <= max(3, Double(width) * 0.22) }

        init(_ b: Blob) { minX = b.minX; minY = b.minY; maxX = b.maxX; maxY = b.maxY; pixels = b.pixels }

        mutating func absorb(_ o: Cluster) {
            minX = min(minX, o.minX); minY = min(minY, o.minY); maxX = max(maxX, o.maxX); maxY = max(maxY, o.maxY)
            pixels += o.pixels
            parts += o.parts
        }
    }

    var meanScore: Double { scores.isEmpty ? 0 : scores.reduce(0, +) / Double(scores.count) }

    init(ink: InkImage, blobs: [Blob]) {
        self.ink = ink
        var cs = blobs.map(Cluster.init)
        let normal = cs.filter { !$0.isBarLike && $0.pixels.count > 4 }.map { Double($0.height) }.sorted()
        refH = normal.isEmpty ? Double(cs.map(\.height).max() ?? 10) : normal[normal.count / 2]
        Self.markFractionBars(&cs, refH: refH)
        cs = Self.merge(cs, refH: refH)
        if ProcessInfo.processInfo.environment["MATHOCR_DEBUG"] != nil {
            for c in cs { print("cluster x\(c.minX)-\(c.maxX) y\(c.minY)-\(c.maxY) parts\(c.parts) bar\(c.isBarLike) frac\(c.isFractionBar)") }
            print("refH", refH)
        }
        Self.markSqrt(&cs, ink: ink)
        clusters = cs
    }

    // MARK: 分数の線

    static func markFractionBars(_ cs: inout [Cluster], refH: Double) {
        for i in cs.indices where cs[i].isBarLike && Double(cs[i].width) >= 0.45 * refH {
            let bar = cs[i]
            let span = (Double(bar.minX) - 1)...(Double(bar.maxX) + 1)
            let above = cs.indices.filter { $0 != i && span.contains(cs[$0].midX) && cs[$0].maxY < bar.minY }
            let below = cs.indices.filter { $0 != i && span.contains(cs[$0].midX) && cs[$0].minY > bar.maxY }
            guard !above.isEmpty, !below.isEmpty else { continue }
            func near(_ list: [Int], up: Bool) -> Int? {
                list.min { a, b in
                    let da = up ? bar.minY - cs[a].maxY : cs[a].minY - bar.maxY
                    let db = up ? bar.minY - cs[b].maxY : cs[b].minY - bar.maxY
                    return da < db
                }
            }
            guard let a = near(above, up: true), let b = near(below, up: false) else { continue }
            // = や ≡ の線どうし、÷ の点は分数ではない
            let snapshot = cs
            func similarBar(_ k: Int) -> Bool { snapshot[k].isBarLike && abs(Double(snapshot[k].width - bar.width)) < 0.35 * Double(bar.width) }
            func tiny(_ k: Int) -> Bool { Double(snapshot[k].width) < 0.35 * refH && Double(snapshot[k].height) < 0.35 * refH }
            if similarBar(a) && similarBar(b) { continue }
            if tiny(a) && tiny(b) { continue }
            let gapA = Double(bar.minY - cs[a].maxY), gapB = Double(cs[b].minY - bar.maxY)
            if gapA > 1.2 * refH || gapB > 1.2 * refH { continue }
            cs[i].isFractionBar = true
        }
    }

    // MARK: 部品をまとめる（i の点、=、≤、± など）

    static func merge(_ input: [Cluster], refH: Double) -> [Cluster] {
        var cs = input
        var changed = true
        while changed {
            changed = false
            outer: for i in cs.indices {
                for j in cs.indices where j > i {
                    let a = cs[i], b = cs[j]
                    guard !a.isFractionBar, !b.isFractionBar else { continue }
                    let overlap = min(a.maxX, b.maxX) - max(a.minX, b.minX) + 1
                    guard Double(overlap) >= 0.45 * Double(min(a.width, b.width)) else { continue }
                    let gap = Double(max(a.minY, b.minY) - min(a.maxY, b.maxY))
                    guard gap <= 0.55 * refH else { continue }
                    // 間に分数の線があればまとめない
                    let lo = min(a.maxY, b.maxY), hi = max(a.minY, b.minY)
                    if input.contains(where: { $0.isFractionBar && $0.minY >= lo && $0.maxY <= hi && $0.minX <= max(a.minX, b.minX) && $0.maxX >= min(a.maxX, b.maxX) }) { continue }
                    let tinyA = Double(a.width) < 0.4 * refH && Double(a.height) < 0.4 * refH
                    let tinyB = Double(b.width) < 0.4 * refH && Double(b.height) < 0.4 * refH
                    let similarWidth = Double(min(a.width, b.width)) / Double(max(a.width, b.width)) > 0.55
                    let upper = a.minY < b.minY ? a : b, lower = a.minY < b.minY ? b : a
                    let stackedThin = Double(min(a.width, b.width)) / Double(max(a.width, b.width)) > 0.7
                        && Double(overlap) >= 0.7 * Double(min(a.width, b.width)) && gap <= 0.3 * refH
                        && Double(lower.height) < 0.5 * Double(upper.height)
                    let flatPair = Double(min(a.width, b.width)) / Double(max(a.width, b.width)) > 0.75
                        && Double(overlap) >= 0.8 * Double(min(a.width, b.width)) && gap <= 0.35 * refH
                        && Double(a.height) < 0.45 * refH && Double(b.height) < 0.45 * refH
                    let ok = flatPair || (tinyA || tinyB) && (tinyA != tinyB || (tinyA && tinyB))
                        || (a.isBarLike && b.isBarLike && similarWidth)
                        || ((a.isBarLike || b.isBarLike) && similarWidth && gap <= 0.5 * refH)
                        || stackedThin
                    guard ok else { continue }
                    // 2つの点だけ（: など）は、縦に近いときだけ
                    if tinyA && tinyB && gap > 0.5 * refH { continue }
                    cs[i].absorb(b)
                    cs.remove(at: j)
                    changed = true
                    break outer
                }
            }
        }
        return cs
    }

    // MARK: 根号

    static func markSqrt(_ cs: inout [Cluster], ink: InkImage) {
        for i in cs.indices where !cs[i].isFractionBar && cs[i].width > cs[i].height {
            let c = cs[i]
            let inside = cs.indices.filter { j in
                j != i && Double(cs[j].minX) > Double(c.minX) + 0.25 * Double(c.height) * 0.5 && cs[j].maxX <= c.maxX + 2
                    && cs[j].minY > c.minY && cs[j].maxY <= c.maxY + 2
            }
            guard !inside.isEmpty else { continue }
            // 上の端に横の線があるか
            let rows = max(1, c.height / 8)
            var longest = 0
            for y in c.minY..<(c.minY + rows) {
                var run = 0
                for x in c.minX...c.maxX { if ink[x, y] { run += 1; longest = max(longest, run) } else { run = 0 } }
            }
            if Double(longest) > 0.5 * Double(c.width) { cs[i].isSqrt = true }
        }
    }

    // MARK: 読む

    mutating func parseAll() -> String {
        parse(Array(clusters.indices))
    }

    mutating func parse(_ ids: [Int]) -> String {
        guard !ids.isEmpty else { return "" }
        // いちばん幅の広い分数の線か根号から分ける
        let structural = ids.filter { clusters[$0].isFractionBar || clusters[$0].isSqrt }
        if let s = structural.max(by: { clusters[$0].width < clusters[$1].width }) {
            let c = clusters[s]
            let rest = ids.filter { $0 != s }
            if c.isFractionBar {
                let span = (Double(c.minX) - 2)...(Double(c.maxX) + 2)
                let above = rest.filter { span.contains(clusters[$0].midX) && clusters[$0].maxY < c.minY }
                let below = rest.filter { span.contains(clusters[$0].midX) && clusters[$0].minY > c.maxY }
                let used = Set(above + below)
                let left = rest.filter { !used.contains($0) && clusters[$0].midX < c.midX }
                let right = rest.filter { !used.contains($0) && clusters[$0].midX >= c.midX }
                return parse(left) + "\\frac{\(parse(above))}{\(parse(below))}" + parse(right)
            } else {
                let inside = rest.filter { clusters[$0].minX > c.minX && clusters[$0].maxX <= c.maxX + 2 && clusters[$0].minY > c.minY && clusters[$0].maxY <= c.maxY + 2 }
                let used = Set(inside)
                let left = rest.filter { !used.contains($0) && clusters[$0].midX < c.midX }
                let right = rest.filter { !used.contains($0) && clusters[$0].midX >= c.midX }
                return parse(left) + "\\sqrt{\(parse(inside))}" + parse(right)
            }
        }
        return sequence(ids)
    }

    struct Read {
        var id: Int
        var candidates: [(GlyphTemplates.Template, Double)]
        var best: GlyphTemplates.Template { candidates[0].0 }
    }

    /// 左から並べて読み、上付き・下付きを見分ける。
    mutating func sequence(_ ids: [Int]) -> String {
        // ∑ ∏ などの大きな記号の上下にある添字を先に取り出す
        var ids = ids
        var limits: [Int: (String, String)] = [:]
        for id in ids.sorted(by: { clusters[$0].height > clusters[$1].height }) where ids.contains(id) {
            let c = clusters[id]
            guard Double(c.height) > 1.6 * refH, let best = Matcher.match(c, ink: ink, top: 1, lowRes: useLowRes).first,
                  ["∑", "∏", "∫", "∮", "⋃", "⋂"].contains(best.0.char) else { continue }
            let span = Double(c.minX - 2)...Double(c.maxX + 2)
            let above = ids.filter { $0 != id && span.contains(clusters[$0].midX) && clusters[$0].maxY < c.minY }
            let below = ids.filter { $0 != id && span.contains(clusters[$0].midX) && clusters[$0].minY > c.maxY }
            guard !above.isEmpty || !below.isEmpty else { continue }
            let used = Set(above + below)
            ids.removeAll { used.contains($0) }
            limits[id] = (parse(below), parse(above))
        }
        // くっついた文字（低い解像度の "ax" など）は、縦に切ってよく読めるなら分ける
        var split: [Int] = []
        for id in ids { split += splitIfTouching(id, depth: 0) }
        ids = split
        let sorted = ids.sorted { clusters[$0].minX < clusters[$1].minX }
        var reads = sorted.map { Read(id: $0, candidates: Matcher.match(clusters[$0], ink: ink, lowRes: useLowRes)) }
        reads.removeAll { $0.candidates.isEmpty }
        guard !reads.isEmpty else { return "" }

        // 文字ごとに、その文字なら x の高さと基準線はどこかを見積もる
        func implied(_ r: Read, _ t: GlyphTemplates.Template) -> (xh: Double, base: Double)? {
            let c = clusters[r.id]
            guard t.relHeight > 0.15 else { return nil }
            let xh = Double(c.height) / t.relHeight
            return (xh, c.midY + t.relCenter * xh)
        }
        let letterLike = reads.compactMap { r -> (Double, Double)? in
            let t = r.best
            guard !"−=+·.,′|()[]{}∑∏∫√<>≤≥±×÷→←⇒⇔∈".contains(t.char) else { return nil }
            return implied(r, t)
        }
        let mainXh: Double
        let mainBase: Double
        if letterLike.isEmpty {
            mainXh = refH * 0.7
            mainBase = reads.map { clusters[$0.id].midY }.sorted()[reads.count / 2] + mainXh * 0.5
        } else {
            let xs = letterLike.map(\.0).sorted()
            mainXh = xs[min(xs.count - 1, (xs.count * 3) / 4)]
            let bases = letterLike.filter { $0.0 >= 0.85 * mainXh }.map(\.1).sorted()
            mainBase = bases.isEmpty ? letterLike[0].1 : bases[bases.count / 2]
        }

        // 大きさと位置で、候補を選び直す
        enum Level { case main, sup, sub }
        var items: [(String, Level)] = []
        for i in reads.indices {
            let c = clusters[reads[i].id]
            var bestScore = -Double.infinity
            var chosen = reads[i].candidates[0]
            var level = Level.main
            for (t, shape) in reads[i].candidates {
                for (lv, scale) in [(Level.main, 1.0), (Level.sup, 0.7), (Level.sub, 0.7)] {
                    let xh = mainXh * scale
                    let expectedH = t.relHeight * xh
                    let base: Double
                    switch lv {
                    case .main: base = mainBase
                    case .sup: base = mainBase - mainXh * 0.85
                    case .sub: base = mainBase + mainXh * 0.4
                    }
                    let expectedMid = base - t.relCenter * xh
                    let sizeCost = c.isBarLike ? 0 : abs(log(max(Double(c.height), 1) / max(expectedH, 1)))
                    let posCost = abs(c.midY - expectedMid) / mainXh
                    var score = shape - 0.15 * sizeCost - 0.25 * posCost
                    if lv != .main { score -= 0.06 } // 迷ったら本文の高さ
                    if score > bestScore { bestScore = score; chosen = (t, shape); level = lv }
                }
            }
            if ",.".contains(chosen.0.char) || limits[reads[i].id] != nil { level = .main }
            // 横線（マイナス）は大きさで決められないので、高さだけで決める
            if c.isBarLike {
                let rise = (mainBase - c.midY) / mainXh
                level = rise > 0.95 ? .sup : (rise < 0.25 ? .sub : .main)
            }
            if ProcessInfo.processInfo.environment["MATHOCR_DEBUG"] != nil {
                print("read", chosen.0.char, level, reads[i].candidates.prefix(4).map { "\($0.0.char):\(String(format: "%.2f", $0.1))" })
            }
            scores.append(chosen.1)
            var text = Self.latex(for: chosen.0.char)
            // 背の高い縦の線は、たいてい大きな積分記号
            if ["|", "/", "ʃ"].contains(chosen.0.char), Double(c.height) > 1.8 * refH, !c.isBarLike {
                let next = i + 1 < reads.count ? clusters[reads[i + 1].id] : nil
                if let next, Double(next.height) < 0.8 * refH { text = "\\int " }
            }
            if let (lo, hi) = limits[reads[i].id] {
                text = text.trimmingCharacters(in: .whitespaces)
                if !lo.isEmpty { text += "_{\(lo)}" }
                if !hi.isEmpty { text += "^{\(hi)}" }
                text += " "
            }
            items.append((text, level))
        }

        // 上付き・下付きを {…} にまとめる
        var out = ""
        var i = 0
        while i < items.count {
            let (s, lv) = items[i]
            if lv == .main {
                out += s
                i += 1
                continue
            }
            var j = i
            var group = ""
            while j < items.count, items[j].1 == lv { group += items[j].0; j += 1 }
            out += (lv == .sup ? "^" : "_") + (group.count == 1 ? group : "{\(group)}")
            i = j
        }
        return out
    }

    /// 幅が広く、見本とよく合わないまとまりを、インクの少ない縦の線で2つに分けてみる。
    mutating func splitIfTouching(_ id: Int, depth: Int) -> [Int] {
        let c = clusters[id]
        guard depth < 3, !c.isBarLike, !c.isFractionBar, !c.isSqrt, Double(c.width) > 0.8 * Double(c.height),
              Double(c.height) < 2.5 * refH, c.width >= 8 else { return [id] }
        guard let whole = Matcher.match(c, ink: ink, top: 1, lowRes: useLowRes).first, whole.1 < 0.86 else { return [id] }
        // 列ごとのインクの量
        var cols = [Int](repeating: 0, count: c.width)
        for (x, _) in c.pixels { cols[x - c.minX] += 1 }
        let lo = max(2, c.width / 5), hi = min(c.width - 3, c.width - c.width / 5)
        guard lo < hi else { return [id] }
        let candidates = (lo...hi).sorted { cols[$0] < cols[$1] }.prefix(4)
        var best: (Double, Cluster, Cluster)?
        for cut in candidates {
            let x = c.minX + cut
            let left = c.pixels.filter { $0.0 < x }, right = c.pixels.filter { $0.0 >= x }
            guard left.count > 6, right.count > 6, let l = Self.makeCluster(left), let r = Self.makeCluster(right) else { continue }
            guard let ml = Matcher.match(l, ink: ink, top: 1, lowRes: useLowRes).first, let mr = Matcher.match(r, ink: ink, top: 1, lowRes: useLowRes).first else { continue }
            let score = min(ml.1, mr.1)
            if score > whole.1 + 0.06, score > (best?.0 ?? 0) { best = (score, l, r) }
        }
        guard let (_, l, r) = best else { return [id] }
        clusters[id] = l
        clusters.append(r)
        let rid = clusters.count - 1
        return splitIfTouching(id, depth: depth + 1) + splitIfTouching(rid, depth: depth + 1)
    }

    static func makeCluster(_ pixels: [(Int, Int)]) -> Cluster? {
        guard let f = pixels.first else { return nil }
        var b = Blob(minX: f.0, minY: f.1, maxX: f.0, maxY: f.1, pixels: pixels)
        for (x, y) in pixels { b.minX = min(b.minX, x); b.maxX = max(b.maxX, x); b.minY = min(b.minY, y); b.maxY = max(b.maxY, y) }
        return Cluster(b)
    }

    static func latex(for ch: String) -> String {
        switch ch {
        case "−": return "-"
        case "′": return "'"
        case "∗": return "*"
        case "{": return "\\{"
        case "}": return "\\}"
        default:
            let l = MathSymbols.toLaTeX(ch)
            return l.hasPrefix("\\") ? l + " " : l
        }
    }
}

/// 見本と比べる。
enum Matcher {
    /// めったに出ない文字は少し選ばれにくくする。
    static let prior: [String: Double] = [
        "ι": 0.1, "∓": 0.06, "⟨": 0.08, "⟩": 0.08, "↦": 0.08, "′": 0.04, "∗": 0.04, "ϵ": 0.03, "ϑ": 0.03, "ϱ": 0.05, "ϖ": 0.05, "ϕ": 0.02,
        "ℓ": 0.04, "ℏ": 0.05, "∮": 0.06, "∉": 0.03, "Ξ": 0.04, "υ": 0.04, "ς": 0.05, "l": 0.02, "I": 0.03, "⇔": 0.05,
        "|": 0.02, "!": 0.04, ";": 0.03, ":": 0.02, "∘": 0.03, "⊗": 0.07, "⊕": 0.05, "*": 0.03, "χ": 0.02, "κ": 0.0,
    ]

    static func match(_ c: LayoutParser.Cluster, ink: InkImage, top: Int = 6, lowRes: Bool = false) -> [(GlyphTemplates.Template, Double)] {
        let (cells, norm) = GlyphTemplates.cellsOf(ink, minX: c.minX, minY: c.minY, maxX: c.maxX, maxY: c.maxY, only: c.pixels)
        guard norm > 0 else { return [] }
        let aspect = Double(c.width) / Double(c.height)
        var bestByChar: [String: (GlyphTemplates.Template, Double)] = [:]
        for t in GlyphTemplates.shared.all where lowRes || !t.lowRes {
            var dot: Float = 0
            for k in 0..<cells.count { dot += cells[k] * t.cells[k] }
            let sim = Double(dot / (norm * t.norm))
            let aspectCost = abs(log(aspect / t.aspect))
            var score = sim - 0.25 * min(aspectCost, 2) - (prior[t.char] ?? 0)
            if t.parts != c.parts { score -= 0.1 * Double(min(abs(t.parts - c.parts), 2)) }
            // 数式の英字は斜体なので、立体の英字は少し下げる
            if !t.italic, let f = t.char.unicodeScalars.first, f.isASCII, f.properties.isAlphabetic { score -= 0.03 }
            if score > (bestByChar[t.char]?.1 ?? -.infinity) { bestByChar[t.char] = (t, score) }
        }
        return Array(bestByChar.values.sorted { $0.1 > $1.1 }.prefix(top))
    }
}

/// 読んだ LaTeX を整える。
enum Postprocess {
    static let functions = ["arcsin", "arccos", "arctan", "sinh", "cosh", "tanh", "sin", "cos", "tan", "log", "exp", "lim", "max", "min", "det", "ln"]

    static func tidy(_ s: String) -> String {
        var out = s.replacingOccurrences(of: "<<", with: "\\ll ").replacingOccurrences(of: ">>", with: "\\gg ")
            .replacingOccurrences(of: "\\sim \\sim ", with: "\\approx ")
            .replacingOccurrences(of: "1og", with: "log")
        out = out.replacingOccurrences(of: #"\\theta ?\.(\d)"#, with: "0.$1", options: .regularExpression)
            .replacingOccurrences(of: #"(\d)\.\\theta ?"#, with: "$1.0", options: .regularExpression).replacingOccurrences(of: "l\\sigma g", with: "log")
        for f in functions {
            out = out.replacingOccurrences(of: f, with: "\\\(f) ")
        }
        // \\sin の中に入った \\s\\in など二重の置き換えを防ぐ
        out = out.replacingOccurrences(of: "\\\\", with: "\\")
        while out.contains("  ") { out = out.replacingOccurrences(of: "  ", with: " ") }
        out = out.replacingOccurrences(of: " }", with: "}").replacingOccurrences(of: " ^", with: "^").replacingOccurrences(of: " _", with: "_")
        return out.trimmingCharacters(in: .whitespaces)
    }
}
