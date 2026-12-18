import Foundation
import CoreGraphics
import CoreText
import Testing
@testable import ClipKeeperCore

func textImage(_ text: String, width: Int = 900, height: Int = 160) -> CGImage {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let font = CTFontCreateWithName("Hiragino Sans" as CFString, 56, nil)
    let attr = NSAttributedString(string: text, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0, green: 0, blue: 0, alpha: 1),
    ])
    let line = CTLineCreateWithAttributedString(attr)
    ctx.textPosition = CGPoint(x: 30, y: 55)
    CTLineDraw(line, ctx)
    return ctx.makeImage()!
}

@Suite struct OCRTests {
    @Test func recognizesJapaneseAndEnglish() throws {
        let text = try TextRecognizer.recognize(textImage("請求書 Invoice 2026"), level: .accurate, languages: ["ja-JP", "en-US"])
        #expect(text.contains("請求書"))
        #expect(text.contains("Invoice"))
    }

    @Test func ocrResultIsSearchableAndPendingShrinks() throws {
        let (store, _) = try makeStore()
        let png = ImageTools.encodePNG(textImage("会議室の予約表"))!
        let id = try store.record(try #require(ClipCapture.image(sourceData: png)), source: app).id
        #expect(try store.ocrPendingCount() == 1)
        let pending = try store.imagesAwaitingOCR(limit: 10)
        #expect(pending.map(\.id) == [id])
        let url = store.imagesDirectory.appendingPathComponent(pending[0].imagePath)
        let text = try TextRecognizer.recognize(fileAt: url, level: .accurate, languages: ["ja-JP"])
        try store.saveOCR(clipID: id, text: text, level: .accurate)
        #expect(try store.ocrPendingCount() == 0)
        #expect(try store.summaries(filter: ClipFilter(query: "予約"), limit: 5).map(\.id) == [id])
        #expect(try store.ocrText(clipID: id) == text)
        // 項目を消すと読み取り結果も消える
        try store.delete(ids: [id])
        #expect(try store.ocrText(clipID: id) == nil)
    }
}
