import Foundation
import CoreGraphics

/// 白黒にした画像（インクが true）。行は上から。
struct InkImage {
    let width: Int
    let height: Int
    var ink: [Bool]

    subscript(x: Int, y: Int) -> Bool { ink[y * width + x] }

    /// 灰色にし、背景の色を縁から見て、大津の方法で白黒に分ける。暗い背景なら反転する。
    /// lean: 背景の側へ寄せる割合（0〜1）。にじみの多い拡大した画像では小さくする。
    init?(_ image: CGImage, lean: Int = 6) {
        let w = image.width, h = image.height
        guard w > 0, h > 0, w * h <= 16_000_000 else { return nil }
        var gray = [UInt8](repeating: 255, count: w * h)
        let ok = gray.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        // 縁の明るさの中央値で背景を決める
        var border: [UInt8] = []
        for x in 0..<w { border.append(gray[x]); border.append(gray[(h - 1) * w + x]) }
        for y in 0..<h { border.append(gray[y * w]); border.append(gray[y * w + w - 1]) }
        border.sort()
        let darkBackground = border[border.count / 2] < 128
        if darkBackground { for i in gray.indices { gray[i] = 255 - gray[i] } }
        let t = InkImage.otsu(gray, lean: lean)
        width = w; height = h
        ink = gray.map { $0 < t }
    }

    init(width: Int, height: Int, ink: [Bool]) {
        self.width = width; self.height = height; self.ink = ink
    }

    static func otsu(_ px: [UInt8], lean: Int = 6) -> UInt8 {
        var hist = [Int](repeating: 0, count: 256)
        for p in px { hist[Int(p)] += 1 }
        let total = Double(px.count)
        var sum = 0.0
        for i in 0..<256 { sum += Double(i * hist[i]) }
        var sumB = 0.0, wB = 0.0, best = 0.0, threshold = 128
        for i in 0..<256 {
            wB += Double(hist[i]); if wB == 0 { continue }
            let wF = total - wB; if wF == 0 { break }
            sumB += Double(i * hist[i])
            let mB = sumB / wB, mF = (sum - sumB) / wF
            let between = wB * wF * (mB - mF) * (mB - mF)
            if between > best { best = between; threshold = i }
        }
        // にじんだ細いつなぎ目を切らないよう、背景の側へ寄せる
        return UInt8(min(235, threshold + (255 - threshold) * lean / 10))
    }
}

/// つながったインクのまとまり。
struct Blob {
    var minX: Int, minY: Int, maxX: Int, maxY: Int
    var pixels: [(Int, Int)]

    var width: Int { maxX - minX + 1 }
    var height: Int { maxY - minY + 1 }
    var midX: Double { Double(minX + maxX) / 2 }
    var midY: Double { Double(minY + maxY) / 2 }
}

extension InkImage {
    /// 8方向でつながったまとまりに分ける。小さすぎるもの（ごみ）は捨てる。
    func blobs(minPixels: Int = 2) -> [Blob] {
        var label = [Int32](repeating: -1, count: width * height)
        var out: [Blob] = []
        var stack: [Int] = []
        for start in 0..<(width * height) where ink[start] && label[start] < 0 {
            var b = Blob(minX: Int.max, minY: Int.max, maxX: -1, maxY: -1, pixels: [])
            let id = Int32(out.count)
            label[start] = id
            stack.append(start)
            while let p = stack.popLast() {
                let x = p % width, y = p / width
                b.pixels.append((x, y))
                b.minX = min(b.minX, x); b.maxX = max(b.maxX, x); b.minY = min(b.minY, y); b.maxY = max(b.maxY, y)
                for dy in -1...1 {
                    let ny = y + dy
                    guard ny >= 0 && ny < height else { continue }
                    for dx in -1...1 where dx != 0 || dy != 0 {
                        let nx = x + dx
                        guard nx >= 0 && nx < width else { continue }
                        let q = ny * width + nx
                        if ink[q] && label[q] < 0 { label[q] = id; stack.append(q) }
                    }
                }
            }
            out.append(b)
        }
        return out.filter { $0.pixels.count >= minPixels }
    }
}
