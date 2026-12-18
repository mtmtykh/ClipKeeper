import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageTools {
    public struct Processed: Sendable {
        public var png: Data
        public var thumbnail: Data?
        public var width: Int
        public var height: Int
    }

    public static let thumbnailMaxPixels = 240

    /// 画像を PNG にそろえ、大きさと縮小画像を求める。
    public static func process(_ data: Data) -> Processed? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else { return nil }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        var width = (props?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        var height = (props?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0

        let png: Data
        if let type = CGImageSourceGetType(source) as String?, type == UTType.png.identifier {
            png = data
        } else {
            guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  let encoded = encodePNG(image) else { return nil }
            width = image.width
            height = image.height
            png = encoded
        }
        return Processed(png: png, thumbnail: thumbnail(source), width: width, height: height)
    }

    static func thumbnail(_ source: CGImageSource) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailMaxPixels,
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return encodePNG(thumb)
    }

    public static func encodePNG(_ image: CGImage) -> Data? {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }
}
