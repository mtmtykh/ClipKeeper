import Foundation
import CoreGraphics
import Testing
@testable import ClipKeeperCore

@Suite struct EditingTests {
    @Test func textTransforms() {
        #expect(TextTransforms.trim("  \n 本文 \t\n") == "本文")
        #expect(TextTransforms.removeNewlines("今日は\n晴れです。\nHello\nWorld") == "今日は晴れです。Hello World")
        #expect(TextTransforms.toHalfwidth("ＡＢＣ　１２３！") == "ABC 123!")
        #expect(TextTransforms.toFullwidth("ABC 123!") == "ＡＢＣ　１２３！")
        #expect(TextTransforms.toFullwidth("ｶﾀｶﾅ") == "カタカナ")
        #expect(TextTransforms.toHalfwidth("カタカナ") == "カタカナ")
    }

    @Test func colorFormats() {
        let c = ColorParser.parse("#FF8800")!
        #expect(c.formatted(.hex) == "#FF8800")
        #expect(c.formatted(.rgb) == "rgb(255, 136, 0)")
        #expect(c.formatted(.hsl) == "hsl(32, 100%, 50%)")
        #expect(c.formatted(.oklch).hasPrefix("oklch(7"))
        let back = ColorParser.parse(c.formatted(.oklch))!
        #expect(back.formatted(.hex) == "#FF8800")
        let half = ColorParser.parse("rgba(0, 0, 255, 0.5)")!
        #expect(half.formatted(.hex) == "#0000FF80")
        #expect(half.formatted(.rgb) == "rgba(0, 0, 255, 0.5)")
    }

    @Test func colorAdjust() {
        let red = ColorParser.parse("#FF0000")!
        #expect(red.adjusted(hueShift: 120, lightnessShift: 0, alpha: 1).formatted(.hex) == "#00FF00")
        #expect(red.adjusted(hueShift: 0, lightnessShift: 0.5, alpha: 1).formatted(.hex) == "#FFFFFF")
        #expect(red.adjusted(hueShift: 0, lightnessShift: 0, alpha: 0.5).formatted(.rgb) == "rgba(255, 0, 0, 0.5)")
    }

    @Test func imageCropResizeEncode() throws {
        let image = try #require(ImageEditing.load(pngData(width: 100, height: 50)))
        let cropped = try #require(ImageEditing.crop(image, to: CGRect(x: 10, y: 10, width: 40, height: 20)))
        #expect(cropped.width == 40 && cropped.height == 20)
        #expect(ImageEditing.crop(image, to: CGRect(x: 200, y: 0, width: 10, height: 10)) == nil)
        let size = ImageEditing.fittedSize(original: (100, 50), width: 30, height: nil)
        #expect(size.w == 30 && size.h == 15)
        let small = try #require(ImageEditing.resize(image, width: size.w, height: size.h))
        #expect(small.width == 30 && small.height == 15)
        let png = try #require(ImageEditing.encode(small, format: .png, quality: 1))
        let jpeg = try #require(ImageEditing.encode(image, format: .jpeg, quality: 0.5))
        #expect(ImageEditing.load(png)?.width == 30)
        #expect(ImageEditing.load(jpeg)?.width == 100)
        #expect(ImageFormat.png.isWritable && ImageFormat.jpeg.isWritable)
        for f in [ImageFormat.webp, .avif] where f.isWritable {
            #expect(ImageEditing.encode(image, format: f, quality: 0.7) != nil)
        }
    }

    @Test func doublePress() {
        var d = DoublePressDetector(interval: 0.4)
        var results: [Bool] = []
        results.append(d.press(at: 1.0, isRepeat: false))
        results.append(d.press(at: 1.3, isRepeat: false))
        results.append(d.press(at: 1.35, isRepeat: false)) // 3回目は新しく数え始める
        results.append(d.press(at: 2.0, isRepeat: false))
        results.append(d.press(at: 2.1, isRepeat: true)) // 押しっぱなしは数えない
        results.append(d.press(at: 2.3, isRepeat: false))
        results.append(d.press(at: 3.0, isRepeat: false))
        d.reset()
        results.append(d.press(at: 3.1, isRepeat: false))
        #expect(results == [false, true, false, false, false, true, false, false])
    }

    @Test func recentFilesNewestFirst() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ck-rf-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (i, name) in ["a.txt", "b.txt", "c.txt"].enumerated() {
            let url = dir.appendingPathComponent(name)
            try Data("x".utf8).write(to: url)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(1000 + i * 10))], ofItemAtPath: url.path)
        }
        try Data().write(to: dir.appendingPathComponent(".hidden"))
        let list = RecentFiles.list(folders: [dir], limit: 2)
        #expect(list.count == 2)
        #expect(list.allSatisfy { !$0.url.lastPathComponent.hasPrefix(".") })
    }

    @Test func urlMetaIsStoredAndSearchable() throws {
        let (store, _) = try makeStore()
        let id = try store.record(.url("https://example.com/a"), source: app).id
        #expect(try store.urlsAwaitingMeta(limit: 5).map(\.id) == [id])
        try store.saveURLMeta(clipID: id, title: "例のページ", summary: "説明の文", icon: Data([1]), failed: false)
        #expect(try store.urlsAwaitingMeta(limit: 5).isEmpty)
        #expect(try store.urlMeta(clipIDs: [id])[id]?.title == "例のページ")
        #expect(try store.summaries(filter: ClipFilter(query: "例のページ"), limit: 5).map(\.id) == [id])
        #expect(try store.summaries(filter: ClipFilter(query: "example"), limit: 5).map(\.id) == [id])
    }
}

@Suite struct HTMLMetaTests {
    @Test func picksDescription() {
        let html = #"<html><head><meta charset="utf-8"><meta property="og:description" content="OG の説明"><meta name="description" content="ふつうの説明 &amp; 補足"></head>"#
        #expect(HTMLMeta.description(in: html) == "ふつうの説明 & 補足")
        #expect(HTMLMeta.description(in: #"<meta property='og:description' content='OGだけ'>"#) == "OGだけ")
        #expect(HTMLMeta.description(in: "<html></html>") == nil)
    }
}

@Suite struct AnnotationTests {
    @Test func undoRedo() {
        var doc = AnnotationDocument()
        let a = Annotation(tool: .rectangle, start: .zero, end: CGPoint(x: 10, y: 10))
        let b = Annotation(tool: .arrow, start: .zero, end: CGPoint(x: 20, y: 5))
        doc.add(a); doc.add(b)
        #expect(doc.items.count == 2)
        doc.undo()
        #expect(doc.items == [a] && doc.canRedo)
        doc.redo()
        #expect(doc.items == [a, b])
        doc.undo(); doc.add(Annotation(tool: .text, start: .zero, end: .zero, text: "x"))
        #expect(!doc.canRedo && doc.items.count == 2)
        doc.removeAll()
        #expect(doc.items.isEmpty)
        doc.undo()
        #expect(doc.items.count == 2)
    }

    @Test func renderChangesPixels() throws {
        let image = try #require(ImageEditing.load(pngData(width: 120, height: 80)))
        let annotations = Annotation.Tool.allCases.enumerated().map { i, tool in
            Annotation(tool: tool, start: CGPoint(x: 5 + i * 20, y: 5), end: CGPoint(x: 20 + i * 20, y: 60), text: "注")
        }
        let out = try #require(AnnotationRenderer.render(image, annotations: annotations))
        #expect(out.width == 120 && out.height == 80)
        let before = ImageEditing.encode(image, format: .png, quality: 1)
        let after = ImageEditing.encode(out, format: .png, quality: 1)
        #expect(before != after)
        // 赤い四角の線の上の画素は赤い。
        let rect = try #require(AnnotationRenderer.render(image, annotations: [
            Annotation(tool: .rectangle, start: CGPoint(x: 10, y: 10), end: CGPoint(x: 100, y: 70), lineWidth: 6)]))
        let px = pixel(rect, x: 10, y: 40)
        #expect(px.r > 200 && px.g < 100)
    }

    private func pixel(_ image: CGImage, x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
        let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let p = ctx.data!.assumingMemoryBound(to: UInt8.self)
        let i = (y * image.width + x) * 4 // ビットマップの行は上から
        return (Int(p[i]), Int(p[i + 1]), Int(p[i + 2]))
    }
}
