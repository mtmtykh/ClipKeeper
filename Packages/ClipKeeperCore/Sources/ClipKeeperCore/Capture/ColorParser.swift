import Foundation

/// 文字が色の表記かどうかを見分ける。
public enum ColorParser {
    public struct RGBA: Equatable, Sendable {
        public var r: Double, g: Double, b: Double, a: Double
        public init(r: Double, g: Double, b: Double, a: Double) {
            self.r = r; self.g = g; self.b = b; self.a = a
        }
    }

    public static func isColor(_ string: String) -> Bool { parse(string) != nil }

    public static func parse(_ raw: String) -> RGBA? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, s.count <= 64 else { return nil }
        if s.hasPrefix("#") { return parseHex(String(s.dropFirst())) }
        let lower = s.lowercased()
        guard let open = lower.firstIndex(of: "("), lower.hasSuffix(")") else { return nil }
        let name = String(lower[..<open])
        let body = lower[lower.index(after: open)..<lower.index(before: lower.endIndex)]
        let parts = body
            .replacingOccurrences(of: "/", with: " ")
            .replacingOccurrences(of: ",", with: " ")
            .split(separator: " ")
            .map(String.init)
        switch name {
        case "rgb", "rgba": return parseRGB(parts)
        case "hsl", "hsla": return parseHSL(parts)
        case "oklch": return parseOKLCH(parts)
        default: return nil
        }
    }

    static func parseHex(_ h: String) -> RGBA? {
        guard [3, 4, 6, 8].contains(h.count), h.allSatisfy(\.isHexDigit) else { return nil }
        var chars = Array(h)
        if chars.count <= 4 { chars = chars.flatMap { [$0, $0] } }
        func byte(_ i: Int) -> Double { Double(Int(String(chars[i * 2...i * 2 + 1]), radix: 16)!) / 255 }
        return RGBA(r: byte(0), g: byte(1), b: byte(2), a: chars.count == 8 ? byte(3) : 1)
    }

    static func number(_ s: String, percentScale: Double) -> Double? {
        if s.hasSuffix("%") { return Double(s.dropLast()).map { $0 / 100 * percentScale } }
        return Double(s)
    }

    static func alpha(_ parts: [String]) -> Double? {
        guard parts.count == 4 else { return parts.count == 3 ? 1 : nil }
        guard let a = number(parts[3], percentScale: 1), (0...1).contains(a) else { return nil }
        return a
    }

    static func parseRGB(_ p: [String]) -> RGBA? {
        guard p.count == 3 || p.count == 4,
              let r = number(p[0], percentScale: 255), let g = number(p[1], percentScale: 255),
              let b = number(p[2], percentScale: 255), let a = alpha(p),
              [r, g, b].allSatisfy({ (0...255).contains($0) }) else { return nil }
        return RGBA(r: r / 255, g: g / 255, b: b / 255, a: a)
    }

    static func parseHSL(_ p: [String]) -> RGBA? {
        guard p.count == 3 || p.count == 4,
              let h = Double(p[0].replacingOccurrences(of: "deg", with: "")),
              p[1].hasSuffix("%"), p[2].hasSuffix("%"),
              let s = number(p[1], percentScale: 1), let l = number(p[2], percentScale: 1),
              let a = alpha(p), (0...1).contains(s), (0...1).contains(l) else { return nil }
        let c = (1 - abs(2 * l - 1)) * s
        let hp = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60
        let x = c * (1 - abs(hp.truncatingRemainder(dividingBy: 2) - 1))
        let (r1, g1, b1): (Double, Double, Double)
        switch hp {
        case 0..<1: (r1, g1, b1) = (c, x, 0)
        case 1..<2: (r1, g1, b1) = (x, c, 0)
        case 2..<3: (r1, g1, b1) = (0, c, x)
        case 3..<4: (r1, g1, b1) = (0, x, c)
        case 4..<5: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        let m = l - c / 2
        return RGBA(r: r1 + m, g: g1 + m, b: b1 + m, a: a)
    }

    static func parseOKLCH(_ p: [String]) -> RGBA? {
        guard p.count == 3 || p.count == 4,
              let l = number(p[0], percentScale: 1), let c = number(p[1], percentScale: 0.4),
              let h = Double(p[2].replacingOccurrences(of: "deg", with: "")), let a = alpha(p) else { return nil }
        let rad = h * .pi / 180
        let A = c * cos(rad), B = c * sin(rad)
        let l_ = l + 0.3963377774 * A + 0.2158037573 * B
        let m_ = l - 0.1055613458 * A - 0.0638541728 * B
        let s_ = l - 0.0894841775 * A - 1.2914855480 * B
        let (L, M, S) = (l_ * l_ * l_, m_ * m_ * m_, s_ * s_ * s_)
        let lin = [
            4.0767416621 * L - 3.3077115913 * M + 0.2309699292 * S,
            -1.2684380046 * L + 2.6097574011 * M - 0.3413193965 * S,
            -0.0041960863 * L - 0.7034186147 * M + 1.7076147010 * S,
        ]
        let srgb = lin.map { v -> Double in
            let x = min(max(v, 0), 1)
            return x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
        }
        return RGBA(r: srgb[0], g: srgb[1], b: srgb[2], a: a)
    }
}
