import Foundation
import CoreGraphics
@testable import ClipKeeperCore

func makeStore() throws -> (ClipStore, URL) {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ClipKeeperTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let store = ClipStore(database: try AppDatabase.inMemory(), imagesDirectory: dir.appendingPathComponent("Images"))
    return (store, dir)
}

func pngData(width: Int = 10, height: Int = 8) -> Data {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ImageTools.encodePNG(ctx.makeImage()!)!
}

let app = SourceApp(bundleID: "com.example.app", name: "Example")
