import Foundation
import ImageIO
import CoreGraphics
import Testing
@testable import ClipKeeperCore

struct FormulaModelTests {
    @Test(arguments: [
        ("x ^ { 2 } + y ^ { 2 }", "x^{2}+y^{2}"),
        ("\\frac { a } { b }", "\\frac{a}{b}"),
        ("a c", "a c"),
        ("\\operatorname * { m a x } _ { x }", "\\operatorname*{max}_{x}"),
        ("\\alpha + \\beta", "\\alpha+\\beta"),
    ])
    func postProcessMatchesPix2tex(_ pair: (String, String)) {
        #expect(FormulaModelRunner.postProcess(pair.0) == pair.1)
    }

    func image(_ name: String) throws -> CGImage {
        let dir = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil)).appendingPathComponent("math")
        let src = try #require(CGImageSourceCreateWithURL(dir.appendingPathComponent(name) as CFURL, nil))
        return try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
    }

    @Test func preprocessGivesMultiplesOf32WithinLimits() throws {
        for name in ["m01.png", "m05.png", "n19_300.png"] {
            let p = try #require(Preprocess.prepare(try image(name), glyphHeight: 9, maxW: 672, maxH: 192))
            #expect(p.width % 32 == 0 && p.height % 32 == 0)
            #expect(p.width <= 672 && p.height <= 192)
            #expect(p.pixels.count == p.width * p.height)
            // 白地に黒: 平均は明るい
            #expect(p.pixels.reduce(0, +) / Float(p.pixels.count) > 0.5)
        }
    }

    /// 模型が入っている Mac でだけ、実際に読んでみる。
    @Test func readsWithInstalledModel() throws {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/ClipKeeper/Models/Formula")
        guard FormulaModelRunner.isInstalled(at: dir) else { return }
        let runner = try FormulaModelRunner(directory: dir)
        let out = try #require(try runner.recognize(try image("n06_144.png")))
        #expect(!out.isEmpty)
        #expect(out.contains("\\sqrt"))
    }
}
