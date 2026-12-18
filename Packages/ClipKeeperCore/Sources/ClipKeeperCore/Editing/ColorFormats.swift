import Foundation

public enum ColorFormat: String, Codable, CaseIterable, Sendable {
    case hex, rgb, hsl, oklch
}

/// 色の形式の変換と、色合い・明るさ・透明度の調整。
public extension ColorParser.RGBA {
    init(hue: Double, saturation: Double, lightness: Double, alpha: Double) {
        let c = ColorParser.parseHSL([String(hue), "\(saturation * 100)%", "\(lightness * 100)%", String(alpha)])!
        self = c
    }

    /// HSL（色合いは 0〜360、ほかは 0〜1）。
    var hsl: (h: Double, s: Double, l: Double) {
        let maxV = max(r, g, b), minV = min(r, g, b)
        let l = (maxV + minV) / 2
        guard maxV != minV else { return (0, 0, l) }
        let d = maxV - minV
        let s = l > 0.5 ? d / (2 - maxV - minV) : d / (maxV + minV)
        var h: Double
        switch maxV {
        case r: h = (g - b) / d + (g < b ? 6 : 0)
        case g: h = (b - r) / d + 2
        default: h = (r - g) / d + 4
        }
        h *= 60
        return (h, s, l)
    }

    /// OKLCH（L は 0〜1、C はおよそ 0〜0.4、H は 0〜360）。
    var oklch: (l: Double, c: Double, h: Double) {
        func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let (lr, lg, lb) = (lin(r), lin(g), lin(b))
        let l_ = cbrt(0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb)
        let m_ = cbrt(0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb)
        let s_ = cbrt(0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb)
        let L = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
        let A = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
        let B = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
        let C = sqrt(A * A + B * B)
        var H = atan2(B, A) * 180 / .pi
        if H < 0 { H += 360 }
        return (L, C, C < 0.0001 ? 0 : H)
    }

    func formatted(_ format: ColorFormat) -> String {
        func byte(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        func trim(_ v: Double, _ digits: Int) -> String {
            var s = String(format: "%.\(digits)f", v)
            if s.contains(".") {
                while s.hasSuffix("0") { s.removeLast() }
                if s.hasSuffix(".") { s.removeLast() }
            }
            return s
        }
        let hasAlpha = a < 0.999
        switch format {
        case .hex:
            let base = String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
            return hasAlpha ? base + String(format: "%02X", byte(a)) : base
        case .rgb:
            return hasAlpha ? "rgba(\(byte(r)), \(byte(g)), \(byte(b)), \(trim(a, 2)))" : "rgb(\(byte(r)), \(byte(g)), \(byte(b)))"
        case .hsl:
            let (h, s, l) = hsl
            let body = "\(Int(h.rounded()) % 360), \(Int((s * 100).rounded()))%, \(Int((l * 100).rounded()))%"
            return hasAlpha ? "hsla(\(body), \(trim(a, 2)))" : "hsl(\(body))"
        case .oklch:
            let (l, c, h) = oklch
            let body = "\(trim(l * 100, 1))% \(trim(c, 3)) \(trim(h, 1))"
            return hasAlpha ? "oklch(\(body) / \(trim(a, 2)))" : "oklch(\(body))"
        }
    }

    /// 色合い（度）、明るさ（-1〜1）、透明度（0〜1）を変える。
    func adjusted(hueShift: Double, lightnessShift: Double, alpha newAlpha: Double) -> ColorParser.RGBA {
        let (h, s, l) = hsl
        var nh = (h + hueShift).truncatingRemainder(dividingBy: 360)
        if nh < 0 { nh += 360 }
        let nl = min(max(l + lightnessShift, 0), 1)
        return ColorParser.RGBA(hue: nh, saturation: s, lightness: nl, alpha: min(max(newAlpha, 0), 1))
    }
}
