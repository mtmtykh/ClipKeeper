import Foundation
import ImageIO
import ClipKeeperCore

// 使い方: MathOCRProbe expected.tsv（各行: 画像のパス<TAB>期待する LaTeX）
let args = CommandLine.arguments
if args.count > 1 && args[1] == "--bench-templates" {
    let t0 = Date(); MathRecognizer.preload(); print("見本の準備", Int(Date().timeIntervalSince(t0) * 1000), "ms")
    exit(0)
}
if args.count > 1 && args[1] == "--bench-text" {
    // 1万文字の文で、各変換の速さを測る（10回の中央値）
    let pdfLine = "The experi-\nmental results of neural net-\nworks show that the pro-\nposed method is 10mm faster、 and α ≤ β².\n"
    let text = String(repeating: pdfLine, count: 10_000 / pdfLine.count + 1).prefix(10_000)
    let bib = String(repeating: "@article{k, title={Attention is all you need}, author={Vaswani, Ashish and Shazeer, Noam}, journal={NeurIPS}, year={2017}, abstract={long {nested} text}}\n", count: 70).prefix(10_000)
    WordList.shared.preload()
    var settings = AcademicSettings()
    settings.unitStyle = .latex
    for t in TextTransform.allCases {
        let input = t == .bibtex ? String(bib) : String(text)
        var times: [Double] = []
        for _ in 0..<10 {
            let t0 = Date(); _ = try? t.apply(input, settings: settings); times.append(Date().timeIntervalSince(t0) * 1000)
        }
        times.sort()
        print(t.rawValue, String(format: "%.2f ms", times[5]), "(\(input.count) 文字)")
    }
    exit(0)
}
// --list-gemini: 使えるモデルの一覧（キーは環境変数 GEMINI_API_KEY）
if args.count > 1 && args[1] == "--list-gemini" {
    let key = ProcessInfo.processInfo.environment["GEMINI_API_KEY"] ?? ""
    for m in try await GeminiFormula.listModels(apiKey: key) { print(m) }
    exit(0)
}
// --model <dir> を付けると、学習済みの模型で読む
var modelRunner: FormulaModelRunner?
var argv = args
var hybrid: Double?
if let i = argv.firstIndex(of: "--hybrid") { hybrid = Double(argv[i + 1]); argv.removeSubrange(i...(i + 1)) }
if let i = argv.firstIndex(of: "--model") {
    modelRunner = try FormulaModelRunner(directory: URL(fileURLWithPath: argv[i + 1]))
    argv.removeSubrange(i...(i + 1))
}
// --gemini <model> を付けると Gemini で読む（キーは環境変数 GEMINI_API_KEY、--gap 秒ずつ空ける）
var geminiModel: String?
var gap = 4.5
if let i = argv.firstIndex(of: "--gemini") { geminiModel = argv[i + 1]; argv.removeSubrange(i...(i + 1)) }
if let i = argv.firstIndex(of: "--gap") { gap = Double(argv[i + 1]) ?? gap; argv.removeSubrange(i...(i + 1)) }
let geminiKey = ProcessInfo.processInfo.environment["GEMINI_API_KEY"] ?? ""
let tsv = try String(contentsOfFile: argv[1], encoding: .utf8)
let dir = (argv[1] as NSString).deletingLastPathComponent
MathRecognizer.preload()
var ok = 0, total = 0
func norm(_ s: String) -> String { LatexEquivalence.key(s) }
for line in tsv.split(separator: "\n") {
    let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
    let path = parts[0].hasPrefix("/") ? parts[0] : dir + "/" + parts[0]
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { print("読めない", path); continue }
    let t0 = Date()
    if let gm = geminiModel {
        let png = try Data(contentsOf: URL(fileURLWithPath: path))
        var latex = "nil", note = ""
        do { latex = try await GeminiFormula.recognize(png: png, apiKey: geminiKey, model: gm) }
        catch { note = " [\(error)]".prefix(160).description }
        let ms = Int(Date().timeIntervalSince(t0) * 1000)
        total += 1
        let good = norm(latex) == norm(parts[1])
        if good { ok += 1 }
        print(good ? "✓" : "✗", String(format: "%5dms", ms), parts[1], "→", latex + note)
        fflush(stdout)
        try await Task.sleep(nanoseconds: UInt64(gap * 1e9))
        continue
    }
    let r: MathRecognizer.Result? = hybrid != nil
        ? { let own = MathRecognizer.recognize(img); if let own, own.confidence >= hybrid! { return own }
            return (try? modelRunner!.recognize(img)).flatMap { $0 }.map { MathRecognizer.Result(latex: $0, unicode: "", confidence: 0) } ?? own }()
        : modelRunner != nil
        ? (try? modelRunner!.recognize(img)).flatMap { $0 }.map { MathRecognizer.Result(latex: $0, unicode: "", confidence: 1) }
        : MathRecognizer.recognize(img)
    let ms = Int(Date().timeIntervalSince(t0) * 1000)
    total += 1
    let good = norm(r?.latex ?? "") == norm(parts[1])
    if good { ok += 1 }
    print(good ? "✓" : "✗", String(format: "%4dms", ms), parts[1], "→", r?.latex ?? "nil", String(format: "(%.2f)", r?.confidence ?? 0))
}
print("正解 \(ok)/\(total)")
