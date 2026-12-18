import Foundation
import ImageIO
import Testing
@testable import ClipKeeperCore

@Suite struct MathOCRTests {
    /// pdflatex で組んだ数式の画像（144〜300 dpi）を読み、8割以上が完全に合うこと。
    @Test func recognizesCompiledFormulas() throws {
        let dir = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil)).appendingPathComponent("math")
        let rows = try String(contentsOf: dir.appendingPathComponent("expected.tsv"), encoding: .utf8)
            .split(separator: "\n").map { $0.split(separator: "\t", maxSplits: 1).map(String.init) }
        var ok = 0
        var misses: [String] = []
        MathRecognizer.preload()
        for row in rows {
            let src = try #require(CGImageSourceCreateWithURL(dir.appendingPathComponent(row[0]) as CFURL, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
            let got = MathRecognizer.recognize(image)?.latex ?? ""
            if got.filter({ !$0.isWhitespace }) == row[1].filter({ !$0.isWhitespace }) { ok += 1 } else { misses.append("\(row[1]) → \(got)") }
        }
        #expect(Double(ok) >= Double(rows.count) * 0.8, "\(ok)/\(rows.count): \(misses)")
    }

    @Test func unicodeFormIsProduced() throws {
        let dir = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil)).appendingPathComponent("math")
        let src = try #require(CGImageSourceCreateWithURL(dir.appendingPathComponent("m09.png") as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
        let r = try #require(MathRecognizer.recognize(image))
        #expect(r.unicode.filter { !$0.isWhitespace } == "σ²≤κ")
    }

    @Test func blankImageGivesNil() {
        let ctx = CGContext(data: nil, width: 50, height: 30, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        ctx.setFillColor(gray: 1, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: 50, height: 30))
        #expect(MathRecognizer.recognize(ctx.makeImage()!) == nil)
    }
}

@Suite struct GeminiFormulaTests {
    @Test func bodyHasImageAndPrompt() throws {
        let body = try JSONSerialization.jsonObject(with: GeminiFormula.requestBody(png: Data([1, 2, 3]))) as! [String: Any]
        let parts = ((body["contents"] as! [[String: Any]])[0]["parts"] as! [[String: Any]])
        #expect((parts[1]["inline_data"] as! [String: String])["data"] == "AQID")
        #expect((parts[0]["text"] as! String).contains("LaTeX"))
    }

    @Test func parsesAndCleans() throws {
        let resp = #"{"candidates":[{"content":{"parts":[{"text":"```latex\n$\\frac{a}{b}$\n```"}]}}]}"#
        #expect(try GeminiFormula.parseResponse(Data(resp.utf8)) == "\\frac{a}{b}")
        #expect(GeminiFormula.clean("\\[ x^2 \\]") == "x^2")
        #expect(throws: GeminiFormula.Failure.empty) { try GeminiFormula.parseResponse(Data(#"{"candidates":[]}"#.utf8)) }
    }

    @Test func modelList() {
        let json = #"{"models":[{"name":"models/gemini-2.5-flash","supportedGenerationMethods":["generateContent","countTokens"]},{"name":"models/text-embedding-004","supportedGenerationMethods":["embedContent"]},{"name":"models/gemini-embedding-001","supportedGenerationMethods":["generateContent"]}]}"#
        #expect(GeminiFormula.parseModelList(Data(json.utf8)) == ["gemini-2.5-flash"])
    }
}
