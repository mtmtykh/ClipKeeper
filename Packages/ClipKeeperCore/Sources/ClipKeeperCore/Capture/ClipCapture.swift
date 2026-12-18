import Foundation
import CryptoKit

/// クリップボードから読み取り、保存の前の形に整えた内容。
public struct ClipCapture: Equatable, Sendable {
    public var kind: ClipKind
    public var text: String
    public var searchText: String
    public var richData: Data?
    public var richType: String?
    public var imageData: Data?
    public var thumbnail: Data?
    public var imageWidth: Int?
    public var imageHeight: Int?
    public var fileSize: Int64?
    public var charCount: Int
    public var contentHash: String

    /// 検索に入れる文字の上限（極端に長い文で索引が膨らまないように）。
    public static let searchTextLimit = 50_000

    public static func text(_ string: String, richData: Data? = nil, richType: String? = nil) -> ClipCapture {
        ClipCapture(kind: .text, text: string, searchText: limited(string), richData: richData, richType: richType,
                    imageData: nil, thumbnail: nil, imageWidth: nil, imageHeight: nil, fileSize: nil,
                    charCount: string.count, contentHash: hash(.text, string))
    }

    public static func url(_ string: String) -> ClipCapture {
        ClipCapture(kind: .url, text: string, searchText: limited(string), richData: nil, richType: nil,
                    imageData: nil, thumbnail: nil, imageWidth: nil, imageHeight: nil, fileSize: nil,
                    charCount: string.count, contentHash: hash(.url, string))
    }

    public static func color(_ string: String) -> ClipCapture {
        ClipCapture(kind: .color, text: string, searchText: string, richData: nil, richType: nil,
                    imageData: nil, thumbnail: nil, imageWidth: nil, imageHeight: nil, fileSize: nil,
                    charCount: string.count, contentHash: hash(.color, string))
    }

    public static func files(_ urls: [URL], fileManager: FileManager = .default) -> ClipCapture {
        let paths = urls.map(\.path)
        let joined = paths.joined(separator: "\n")
        let names = urls.map(\.lastPathComponent).joined(separator: " ")
        var total: Int64 = 0
        var known = false
        for url in urls {
            if let size = (try? fileManager.attributesOfItem(atPath: url.path))?[.size] as? NSNumber {
                total += size.int64Value
                known = true
            }
        }
        return ClipCapture(kind: .file, text: joined, searchText: limited(names + "\n" + joined), richData: nil, richType: nil,
                           imageData: nil, thumbnail: nil, imageWidth: nil, imageHeight: nil,
                           fileSize: known ? total : nil, charCount: 0, contentHash: hash(.file, joined))
    }

    /// 画像。`sourceData` は PNG か TIFF などの元のデータ。
    public static func image(sourceData: Data) -> ClipCapture? {
        guard let processed = ImageTools.process(sourceData) else { return nil }
        let digest = SHA256.hash(data: sourceData).map { String(format: "%02x", $0) }.joined()
        return ClipCapture(kind: .image, text: "", searchText: "", richData: nil, richType: nil,
                           imageData: processed.png, thumbnail: processed.thumbnail,
                           imageWidth: processed.width, imageHeight: processed.height,
                           fileSize: Int64(processed.png.count), charCount: 0, contentHash: "image:" + digest)
    }

    static func limited(_ s: String) -> String {
        s.utf16.count <= searchTextLimit ? s : String(s.prefix(searchTextLimit))
    }

    static func hash(_ kind: ClipKind, _ s: String) -> String {
        let digest = SHA256.hash(data: Data(s.utf8))
        return kind.rawValue + ":" + digest.map { String(format: "%02x", $0) }.joined()
    }
}
