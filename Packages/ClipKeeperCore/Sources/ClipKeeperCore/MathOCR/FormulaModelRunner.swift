import Foundation
import CoreML
import CoreGraphics

/// 学習済みの模型（pix2tex / LaTeX-OCR を Core ML に変換したもの）で、数式の画像を LaTeX にする。
/// 置き場所のフォルダには FormulaEncoder / FormulaDecoder（.mlpackage か .mlmodelc）、formula_vocab.json、formula_pos.bin を置く。
public final class FormulaModelRunner: @unchecked Sendable {
    struct Vocab: Decodable {
        let tokens: [String]
        let bos: Int, eos: Int, pad: Int
        let maxHeight: Int, maxWidth: Int, patch: Int, dim: Int, length: Int
        let mean: Float, std: Float, glyphHeight: Double
    }

    private let encoder: MLModel
    private let decoder: MLModel
    private let vocab: Vocab
    private let pos: [Float]
    private let lock = NSLock()

    /// 置き場所にそろっていれば読み込む。.mlpackage しかなければ、初回にコンパイルして .mlmodelc を同じ場所に置く。
    public init(directory: URL) throws {
        vocab = try JSONDecoder().decode(Vocab.self, from: Data(contentsOf: directory.appendingPathComponent("formula_vocab.json")))
        let posData = try Data(contentsOf: directory.appendingPathComponent("formula_pos.bin"))
        pos = posData.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        let config = MLModelConfiguration()
        config.computeUnits = .all
        encoder = try MLModel(contentsOf: Self.compiled("FormulaEncoder", in: directory), configuration: config)
        decoder = try MLModel(contentsOf: Self.compiled("FormulaDecoder", in: directory), configuration: config)
    }

    public static func isInstalled(at directory: URL) -> Bool {
        let fm = FileManager.default
        func has(_ name: String) -> Bool {
            fm.fileExists(atPath: directory.appendingPathComponent(name + ".mlmodelc").path)
                || fm.fileExists(atPath: directory.appendingPathComponent(name + ".mlpackage").path)
        }
        return has("FormulaEncoder") && has("FormulaDecoder")
            && fm.fileExists(atPath: directory.appendingPathComponent("formula_vocab.json").path)
            && fm.fileExists(atPath: directory.appendingPathComponent("formula_pos.bin").path)
    }

    static func compiled(_ name: String, in dir: URL) throws -> URL {
        let compiled = dir.appendingPathComponent(name + ".mlmodelc")
        let fm = FileManager.default
        if fm.fileExists(atPath: compiled.path) { return compiled }
        let tmp = try MLModel.compileModel(at: dir.appendingPathComponent(name + ".mlpackage"))
        try? fm.removeItem(at: compiled)
        try fm.moveItem(at: tmp, to: compiled)
        return compiled
    }

    // MARK: - 読む

    public func recognize(_ image: CGImage) throws -> String? {
        guard let input = Preprocess.prepare(image, glyphHeight: vocab.glyphHeight, maxW: vocab.maxWidth, maxH: vocab.maxHeight) else { return nil }
        lock.lock(); defer { lock.unlock() }
        let h = input.height, w = input.width
        let img = try MLMultiArray(shape: [1, 1, NSNumber(value: h), NSNumber(value: w)], dataType: .float32)
        let ip = img.dataPointer.bindMemory(to: Float.self, capacity: h * w)
        for i in 0..<(h * w) { ip[i] = (input.pixels[i] - vocab.mean) / vocab.std }
        // 位置の埋め込み（pix2tex と同じ番号の付け方）
        let hp = h / vocab.patch, wp = w / vocab.patch, cols = vocab.maxWidth / vocab.patch
        var indices = [0]
        for r in 0..<hp { for c in 0..<wp { indices.append(r * (cols - wp) + r * wp + c + 1) } }
        let posArr = try MLMultiArray(shape: [1, NSNumber(value: indices.count), NSNumber(value: vocab.dim)], dataType: .float32)
        let pp = posArr.dataPointer.bindMemory(to: Float.self, capacity: indices.count * vocab.dim)
        for (k, idx) in indices.enumerated() {
            for d in 0..<vocab.dim { pp[k * vocab.dim + d] = pos[idx * vocab.dim + d] }
        }
        let encOut = try encoder.prediction(from: MLDictionaryFeatureProvider(dictionary: ["image": img, "pos": posArr]))
        guard let context = encOut.featureValue(for: "context")?.multiArrayValue else { return nil }

        let L = vocab.length
        let tokens = try MLMultiArray(shape: [1, NSNumber(value: L)], dataType: .int32)
        let tp = tokens.dataPointer.bindMemory(to: Int32.self, capacity: L)
        for i in 0..<L { tp[i] = Int32(vocab.pad) }
        tp[0] = Int32(vocab.bos)
        var n = 1
        var out: [Int] = []
        while n < L {
            let decOut = try decoder.prediction(from: MLDictionaryFeatureProvider(dictionary: ["tokens": tokens, "context": context]))
            guard let logits = decOut.featureValue(for: "logits")?.multiArrayValue else { return nil }
            let next = Self.argmax(logits, row: n - 1)
            if next == vocab.eos { break }
            tp[n] = Int32(next)
            out.append(next)
            n += 1
        }
        let raw = out.map { $0 < vocab.tokens.count ? vocab.tokens[$0] : "" }.joined()
            .replacingOccurrences(of: "Ġ", with: " ").trimmingCharacters(in: .whitespaces)
        let result = Self.postProcess(raw)
        return result.isEmpty ? nil : result
    }

    static func argmax(_ a: MLMultiArray, row: Int) -> Int {
        let vocabSize = a.shape[2].intValue
        let stride1 = a.strides[1].intValue, stride2 = a.strides[2].intValue
        var best = 0
        var bestV = -Float.infinity
        switch a.dataType {
        case .float16:
            #if arch(arm64)
            let p = a.dataPointer.bindMemory(to: Float16.self, capacity: a.count)
            for v in 0..<vocabSize { let x = Float(p[row * stride1 + v * stride2]); if x > bestV { bestV = x; best = v } }
            #else
            // Intel の Mac には Float16 の型がないので、1 つずつ数として読む（遅いが結果は同じ）
            for v in 0..<vocabSize {
                let x = a[row * stride1 + v * stride2].floatValue
                if x > bestV { bestV = x; best = v }
            }
            #endif
        case .double:
            let p = a.dataPointer.bindMemory(to: Double.self, capacity: a.count)
            for v in 0..<vocabSize { let x = Float(p[row * stride1 + v * stride2]); if x > bestV { bestV = x; best = v } }
        default:
            let p = a.dataPointer.bindMemory(to: Float.self, capacity: a.count)
            for v in 0..<vocabSize { let x = p[row * stride1 + v * stride2]; if x > bestV { bestV = x; best = v } }
        }
        return best
    }

    /// pix2tex の post_process と同じ: 文字でないものどうしの間の空白を除く。
    public static func postProcess(_ input: String) -> String {
        var s = input
        // \operatorname { … } などの中の空白を除く
        if let re = try? NSRegularExpression(pattern: #"(\\(operatorname|mathrm|text|mathbf)\s?\*? \{.*?\})"#) {
            let ns = s as NSString
            var result = ""
            var last = 0
            for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                result += ns.substring(with: m.range).replacingOccurrences(of: " ", with: "")
                last = m.range.location + m.range.length
            }
            result += ns.substring(from: last)
            s = result
        }
        let letter = "[a-zA-Z]", noletter = #"[\W_^\d]"#
        let patterns = [#"(?!\\ )("# + noletter + #")\s+?("# + noletter + ")",
                        #"(?!\\ )("# + noletter + #")\s+?("# + letter + ")",
                        "(" + letter + #")\s+?("# + noletter + ")"]
        let regexes = patterns.compactMap { try? NSRegularExpression(pattern: $0) }
        while true {
            var news = s
            for re in regexes {
                news = re.stringByReplacingMatches(in: news, range: NSRange(location: 0, length: (news as NSString).length), withTemplate: "$1$2")
            }
            if news == s { break }
            s = news
        }
        return s
    }
}

/// pix2tex と同じ形に画像を整える（白地に黒、文字の範囲で切り、32 の倍数に白で埋める）。
enum Preprocess {
    struct Gray { var width: Int; var height: Int; var pixels: [Float] }   // 0〜255

    static func prepare(_ image: CGImage, glyphHeight target: Double, maxW: Int, maxH: Int) -> (width: Int, height: Int, pixels: [Float])? {
        guard let g0 = gray(image), let g1 = pad32(normalize(g0)) else { return nil }
        // 文字の高さがおよそ target 画素になるよう縮める
        let gh = medianGlyphHeight(g1)
        let s = target / max(gh, 1)
        var g2 = resize(g1, width: max(1, Int(Double(g1.width) * s)), height: max(1, Int(Double(g1.height) * s)))
        // 大きすぎるなら収める
        let r = max(Double(g2.width) / Double(maxW), Double(g2.height) / Double(maxH))
        if r > 1 { g2 = resize(g2, width: max(1, Int(Double(g2.width) / r)), height: max(1, Int(Double(g2.height) / r))) }
        g2 = padMin(g2, minW: 32, minH: 32)
        guard let g3 = pad32(normalize(g2)) else { return nil }
        return (g3.width, g3.height, g3.pixels.map { $0 / 255 })
    }

    static func gray(_ image: CGImage) -> Gray? {
        let w = image.width, h = image.height
        var buf = [UInt8](repeating: 255, count: w * h)
        let ok = buf.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.setFillColor(gray: 1, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? Gray(width: w, height: h, pixels: buf.map(Float.init)) : nil
    }

    /// 明るさを 0〜255 に広げ、暗い地なら反転して白地に黒にする。
    static func normalize(_ g: Gray) -> Gray {
        let lo = g.pixels.min() ?? 0, hi = g.pixels.max() ?? 255
        let span = max(hi - lo, 1)
        var p = g.pixels.map { ($0 - lo) / span * 255 }
        let mean = p.reduce(0, +) / Float(max(p.count, 1))
        if mean <= 128 { p = p.map { 255 - $0 } }
        return Gray(width: g.width, height: g.height, pixels: p)
    }

    /// 文字の範囲で切り、幅と高さを 32 の倍数に白で埋める（左上に置く）。
    static func pad32(_ g: Gray) -> Gray? {
        var minX = g.width, minY = g.height, maxX = -1, maxY = -1
        for y in 0..<g.height { for x in 0..<g.width where g.pixels[y * g.width + x] < 128 {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        } }
        guard maxX >= 0 else { return nil }
        let w = maxX - minX + 1, h = maxY - minY + 1
        let W = (w + 31) / 32 * 32, H = (h + 31) / 32 * 32
        var p = [Float](repeating: 255, count: W * H)
        for y in 0..<h { for x in 0..<w { p[y * W + x] = g.pixels[(y + minY) * g.width + x + minX] } }
        return Gray(width: W, height: H, pixels: p)
    }

    static func padMin(_ g: Gray, minW: Int, minH: Int) -> Gray {
        guard g.width < minW || g.height < minH else { return g }
        let W = max(g.width, minW), H = max(g.height, minH)
        var p = [Float](repeating: 255, count: W * H)
        for y in 0..<g.height { for x in 0..<g.width { p[y * W + x] = g.pixels[y * g.width + x] } }
        return Gray(width: W, height: H, pixels: p)
    }

    static func resize(_ g: Gray, width: Int, height: Int) -> Gray {
        let bytes = g.pixels.map { UInt8(max(0, min(255, $0.rounded()))) }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let img = CGImage(width: g.width, height: g.height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: g.width,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider,
                                decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return g }
        var out = [UInt8](repeating: 255, count: width * height)
        out.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            ctx.interpolationQuality = .high
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return Gray(width: width, height: height, pixels: out.map(Float.init))
    }

    /// つながった黒のまとまり（横線を除く）の高さの中央値。
    static func medianGlyphHeight(_ g: Gray) -> Double {
        let ink = InkImage(width: g.width, height: g.height, ink: g.pixels.map { $0 < 128 })
        let hs = ink.blobs(minPixels: 5).filter { Double($0.height) > Double($0.width) * 0.22 }.map(\.height).sorted()
        return hs.isEmpty ? 20 : Double(hs[hs.count / 2])
    }
}
