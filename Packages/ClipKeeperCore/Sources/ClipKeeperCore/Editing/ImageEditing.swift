import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum ImageFormat: String, Codable, CaseIterable, Sendable {
    case png, jpeg, webp, avif

    public var utType: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .webp: return .webP
        case .avif: return UTType("public.avif") ?? UTType(importedAs: "public.avif")
        }
    }

    public var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpeg: return "jpg"
        case .webp: return "webp"
        case .avif: return "avif"
        }
    }

    public var supportsQuality: Bool { self != .png }

    /// この Mac で書き出せるか（CGImageDestinationCopyTypeIdentifiers で確かめる）。
    public var isWritable: Bool {
        ImageEditing.writableTypeIdentifiers.contains(utType.identifier)
    }
}

/// 画像の切り抜き・縮小・形式の変換。
public enum ImageEditing {
    public static let writableTypeIdentifiers: Set<String> = {
        Set((CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? [])
    }()

    public static func load(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: true] as CFDictionary)
    }

    /// 切り抜く。rect は画像の画素の座標（左上が原点）。
    public static func crop(_ image: CGImage, to rect: CGRect) -> CGImage? {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let r = rect.integral.intersection(bounds)
        guard r.width >= 1, r.height >= 1 else { return nil }
        return image.cropping(to: r)
    }

    /// 縮小（拡大）する。
    public static func resize(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0 else { return nil }
        let space = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space.model == .rgb ? space : CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }

    /// 縦横の比を保った大きさ。
    public static func fittedSize(original: (w: Int, h: Int), width: Int?, height: Int?) -> (w: Int, h: Int) {
        let ratio = Double(original.h) / Double(max(original.w, 1))
        if let width { return (width, max(1, Int((Double(width) * ratio).rounded()))) }
        if let height { return (max(1, Int((Double(height) / ratio).rounded())), height) }
        return original
    }

    /// 形式と品質（0〜1）を指定して書き出す。
    public static func encode(_ image: CGImage, format: ImageFormat, quality: Double) -> Data? {
        let out = NSMutableData()
        guard format.isWritable,
              let dest = CGImageDestinationCreateWithData(out, format.utType.identifier as CFString, 1, nil) else { return nil }
        var props: [CFString: Any] = [:]
        if format.supportsQuality { props[kCGImageDestinationLossyCompressionQuality] = min(max(quality, 0), 1) }
        var source = image
        if format == .jpeg, image.alphaInfo != .none, image.alphaInfo != .noneSkipLast, image.alphaInfo != .noneSkipFirst {
            // JPEG は透明を持てないので、白の上に描く。
            source = flatten(image) ?? image
        }
        CGImageDestinationAddImage(dest, source, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    static func flatten(_ image: CGImage) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return ctx.makeImage()
    }
}
