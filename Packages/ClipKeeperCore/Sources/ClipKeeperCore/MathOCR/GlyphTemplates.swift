import Foundation
import CoreGraphics
import CoreText

/// 字形の見本。いくつかの書体で文字を描き、インクの部分だけを小さな格子にしておく。
final class GlyphTemplates: @unchecked Sendable {
    static let shared = GlyphTemplates()
    static let grid = 24

    struct Template {
        let char: String
        /// 幅 / 高さ
        let aspect: Double
        /// grid × grid の濃さ（0〜1）
        let cells: [Float]
        let norm: Float
        /// 文字の高さを、その書体の x の高さで割ったもの（小文字と大文字の見分け用）
        let relHeight: Double
        /// インクの中心の高さ（基準線から上へ、x の高さを1として）
        let relCenter: Double
        let italic: Bool
        /// いくつのまとまりでできているか（± は2つ、+ は1つ）
        let parts: Int
        /// 小さく描いて拡大した見本（拡大して読むときだけ使う）
        var lowRes = false
    }

    private var cached: [Template]?
    private let lock = NSLock()

    var all: [Template] {
        lock.lock(); defer { lock.unlock() }
        if let cached { return cached }
        let t = Self.build()
        cached = t
        return t
    }

    func preload() { _ = all }

    static let latinLower = Array("abcdefghijklmnopqrstuvwxyz").map(String.init)
    static let latinUpper = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ").map(String.init)
    static let digits = Array("0123456789").map(String.init)
    static let greekLower = Array("αβγδεζηθικλμνξπρστυφχψωϵϑϕ").map(String.init)
    static let greekUpper = Array("ΓΔΘΛΞΠΣΦΨΩ").map(String.init)
    static let symbols = ["+", "−", "=", "(", ")", "[", "]", "|", "<", ">", "/", ",", ".", "′", "±", "∓", "×", "÷", "·",
                          "≤", "≥", "≠", "≈", "≡", "∼", "∞", "∂", "∇", "∑", "∏", "∫", "∮", "∈", "∉", "⊂", "⊆", "∪", "∩",
                          "→", "←", "⇒", "⇔", "↦", "∀", "∃", "!", "{", "}", "∝", "⟨", "⟩", "ℓ", "ℏ", "√", ":", ";", "*", "∗", "∘", "⊗", "⊕", "≪", "≫", "⊇", "⊃", "∅", "∧", "∨", "¬", "≅", "≃", "∠", "⊥", "∥"]

    /// 使う書体（あるものだけ）。Latin Modern は TeX が入っていれば使う。
    /// 数式用の斜体の文字（TeX が数式で使う形）と、それが表す文字。
    static let mathItalic: [(String, String)] = {
        var out: [(String, String)] = []
        for (i, c) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() { out.append((String(UnicodeScalar(0x1D434 + i)!), String(c))) }
        for (i, c) in "abcdefghijklmnopqrstuvwxyz".enumerated() {
            out.append((c == "h" ? "\u{210E}" : String(UnicodeScalar(0x1D44E + i)!), String(c)))
        }
        for (i, c) in "αβγδεζηθικλμνξοπρςστυφχψω∂ϵϑϰϕϱϖ".enumerated() where c != "ο" && c != "ϰ" {
            out.append((String(UnicodeScalar(0x1D6FC + i)!), String(c)))
        }
        return out
    }()

    static func fonts(size: CGFloat) -> [(CTFont, Bool)] {
        var out: [(CTFont, Bool)] = []
        let texRoots = ["/usr/local/texlive", "/Library/TeX/Root"]
        let fm = FileManager.default
        var lmFiles: [String] = []
        for root in texRoots {
            guard let years = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for y in years.sorted().reversed() {
                let base = "\(root)/\(y)/texmf-dist/fonts/opentype/public"
                for f in ["lm-math/latinmodern-math.otf", "lm/lmroman10-regular.otf", "lm/lmroman10-italic.otf",
                          "lm/lmroman7-regular.otf", "lm/lmroman7-italic.otf", "lm/lmroman5-regular.otf"] {
                    let path = "\(base)/\(f)"
                    if fm.fileExists(atPath: path) { lmFiles.append(path) }
                }
                if !lmFiles.isEmpty { break }
            }
            if !lmFiles.isEmpty { break }
        }
        for path in lmFiles {
            if let descs = CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: path) as CFURL) as? [CTFontDescriptor],
               let d = descs.first {
                out.append((CTFontCreateWithFontDescriptor(d, size, nil), path.contains("italic")))
            }
        }
        for (name, italic) in [("STIXGeneral-Regular", false), ("STIXGeneral-Italic", true), ("TimesNewRomanPSMT", false),
                               ("TimesNewRomanPS-ItalicMT", true), ("Helvetica", false), ("CMUSerif-Roman", false), ("CMUSerif-Italic", true)] {
            let f = CTFontCreateWithName(name as CFString, size, nil)
            if (CTFontCopyPostScriptName(f) as String) == name { out.append((f, italic)) }
        }
        return out
    }

    static func build() -> [Template] {
        let size: CGFloat = 64
        var out: [Template] = []
        let chars = latinLower + latinUpper + digits + greekLower + greekUpper + symbols
        for (font, italic) in fonts(size: size) {
            let xHeight = Double(CTFontGetXHeight(font))
            let name = CTFontCopyPostScriptName(font) as String
            if name.contains("LatinModernMath") {
                for (glyph, meaning) in mathItalic {
                    if let t = render(glyph, font: font, xHeight: xHeight, italic: true, meaning: meaning) { out.append(t) }
                }
                // 画面の小さな文字を拡大したときの、にじんだ形も見本にする
                let small = CTFontCreateCopyWithAttributes(font, 13, nil, nil)
                let smallXH = Double(CTFontGetXHeight(small))
                for (glyph, meaning) in mathItalic {
                    if let t = renderLowRes(glyph, font: small, xHeight: smallXH, meaning: meaning) { out.append(t) }
                }
                for ch in digits + symbols + greekUpper {
                    if let t = renderLowRes(ch, font: small, xHeight: smallXH, meaning: nil) { out.append(t) }
                }
            }
            for ch in chars {
                // 数字と記号は立体だけ、英字は斜体を主にする（立体も持つ）
                if let t = render(ch, font: font, xHeight: xHeight, italic: italic) { out.append(t) }
            }
        }
        return out
    }

    static func render(_ ch: String, font: CTFont, xHeight: Double, italic: Bool, meaning: String? = nil) -> Template? {
        // 書体にない文字は代わりの書体で描かれてしまうので、あるかを確かめる
        var unichars = Array(ch.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: unichars.count)
        guard CTFontGetGlyphsForCharacters(font, &unichars, &glyphs, unichars.count), glyphs[0] != 0 else { return nil }
        let w = 160, h = 160
        let baseline = 48
        var buf = [UInt8](repeating: 0, count: w * h)
        let drawn = buf.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.setFillColor(gray: 1, alpha: 1)
            var positions = [CGPoint(x: 30, y: CGFloat(baseline))]
            CTFontDrawGlyphs(font, &glyphs, &positions, 1, ctx)
            return true
        }
        guard drawn else { return nil }
        // buf の行0は上。基準線は下から baseline の位置 → 上からは h - baseline
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h { for x in 0..<w where buf[y * w + x] > 100 {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        } }
        guard maxX >= 0 else { return nil }
        let ink = InkImage(width: w, height: h, ink: buf.map { $0 > 100 })
        let cells = cellsOf(ink, minX: minX, minY: minY, maxX: maxX, maxY: maxY)
        let bh = Double(maxY - minY + 1), bw = Double(maxX - minX + 1)
        let baseRow = Double(h - baseline)
        let center = baseRow - Double(minY + maxY) / 2
        let parts = ink.blobs(minPixels: 6).count
        return Template(char: meaning ?? ch, aspect: bw / bh, cells: cells.0, norm: cells.1, relHeight: bh / xHeight,
                        relCenter: center / xHeight, italic: italic, parts: parts)
    }

    /// 小さく描いてから 3 倍に拡大し、読むときと同じ方法で白黒にする。
    static func renderLowRes(_ ch: String, font: CTFont, xHeight: Double, meaning: String?) -> Template? {
        var unichars = Array(ch.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: unichars.count)
        guard CTFontGetGlyphsForCharacters(font, &unichars, &glyphs, unichars.count), glyphs[0] != 0 else { return nil }
        let w = 40, h = 40, baseline = 12
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setFillColor(gray: 0, alpha: 1)
        var positions = [CGPoint(x: 8, y: CGFloat(baseline))]
        CTFontDrawGlyphs(font, &glyphs, &positions, 1, ctx)
        guard let small = ctx.makeImage(), let big = ImageEditing.resize(small, width: w * 3, height: h * 3),
              let ink = InkImage(big) else { return nil }
        guard let blob = ink.blobs(minPixels: 4).max(by: { $0.pixels.count < $1.pixels.count }) else { return nil }
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<ink.height { for x in 0..<ink.width where ink[x, y] {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        } }
        _ = blob
        guard maxX >= 0 else { return nil }
        let cells = cellsOf(ink, minX: minX, minY: minY, maxX: maxX, maxY: maxY)
        let bh = Double(maxY - minY + 1), bw = Double(maxX - minX + 1)
        let baseRow = Double((h - baseline) * 3)
        let xh = xHeight * 3
        return Template(char: meaning ?? ch, aspect: bw / bh, cells: cells.0, norm: cells.1, relHeight: bh / xh,
                        relCenter: (baseRow - Double(minY + maxY) / 2) / xh, italic: meaning != nil, parts: ink.blobs(minPixels: 6).count,
                        lowRes: true)
    }

    /// 範囲のインクを、縦横の比を保って grid × grid に縮める。
    static func cellsOf(_ ink: InkImage, minX: Int, minY: Int, maxX: Int, maxY: Int, only pixels: [(Int, Int)]? = nil) -> ([Float], Float) {
        let g = grid
        let bw = maxX - minX + 1, bh = maxY - minY + 1
        let side = max(bw, bh)
        let offX = (side - bw) / 2, offY = (side - bh) / 2
        var cells = [Float](repeating: 0, count: g * g)
        let scale = Float(g) / Float(side)
        let add: (Int, Int) -> Void = { x, y in
            let cx = min(g - 1, Int(Float(x - minX + offX) * scale))
            let cy = min(g - 1, Int(Float(y - minY + offY) * scale))
            cells[cy * g + cx] += 1
        }
        if let pixels {
            for (x, y) in pixels { add(x, y) }
        } else {
            for y in minY...maxY { for x in minX...maxX where ink[x, y] { add(x, y) } }
        }
        let area = Float(side * side) / Float(g * g)
        var norm: Float = 0
        for i in cells.indices { cells[i] = min(1, cells[i] / max(area, 1)); norm += cells[i] * cells[i] }
        // 少しぼかして、線の太さの違いに強くする
        var blurred = cells
        for y in 0..<g { for x in 0..<g {
            var s: Float = 0, n: Float = 0
            for dy in -1...1 { for dx in -1...1 {
                let nx = x + dx, ny = y + dy
                if nx >= 0 && ny >= 0 && nx < g && ny < g { let wgt: Float = (dx == 0 && dy == 0) ? 4 : 1; s += cells[ny * g + nx] * wgt; n += wgt }
            } }
            blurred[y * g + x] = s / n
        } }
        norm = blurred.reduce(0) { $0 + $1 * $1 }
        return (blurred, sqrt(norm))
    }
}
