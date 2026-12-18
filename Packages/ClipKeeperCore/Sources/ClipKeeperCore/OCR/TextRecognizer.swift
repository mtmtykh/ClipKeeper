import Foundation
import Vision
import CoreGraphics
import ImageIO

public enum RecognitionLevel: String, Codable, CaseIterable, Sendable {
    /// 速さ重視
    case fast
    /// 正確さ重視
    case accurate
}

/// Vision による文字の読み取り。Mac の中だけで行い、通信しない。
public enum TextRecognizer {
    public static func recognize(_ image: CGImage, level: RecognitionLevel, languages: [String]) throws -> String {
        try recognizeLines(image, level: level, languages: languages).map(\.text).joined(separator: "\n")
    }

    /// 段落を見分けて組み立てた文（貼り付け用）。見た目の行の終わりでは改行せず、段落の終わりで改行する。
    public static func recognizeParagraphs(_ image: CGImage, level: RecognitionLevel, languages: [String]) throws -> String {
        LayoutText.compose(try recognizeLines(image, level: level, languages: languages))
    }

    public static func recognizeParagraphs(fileAt url: URL, level: RecognitionLevel, languages: [String]) throws -> String {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return "" }
        return try recognizeParagraphs(image, level: level, languages: languages)
    }

    /// 読み取った行と、その位置。
    public static func recognizeLines(_ image: CGImage, level: RecognitionLevel, languages: [String]) throws -> [OCRLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = level == .fast ? .fast : .accurate
        request.usesLanguageCorrection = level == .accurate
        let supported = Set((try? request.supportedRecognitionLanguages()) ?? [])
        let langs = languages.filter { supported.isEmpty || supported.contains($0) }
        if !langs.isEmpty { request.recognitionLanguages = langs }
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])
        return (request.results ?? []).compactMap { obs in
            obs.topCandidates(1).first.map { OCRLine(text: $0.string, box: obs.boundingBox) }
        }
    }

    public static func recognize(fileAt url: URL, level: RecognitionLevel, languages: [String]) throws -> String {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return "" }
        return try recognize(image, level: level, languages: languages)
    }

    /// 最初の読み取りは準備に時間がかかるので、使う直前に裏で済ませておく。
    public static func prewarm(level: RecognitionLevel, languages: [String]) {
        guard let ctx = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let image = ctx.makeImage() else { return }
        _ = try? recognize(image, level: level, languages: languages)
    }

    /// 選べる言語（Vision が対応しているもの）。
    public static func supportedLanguages(level: RecognitionLevel) -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = level == .fast ? .fast : .accurate
        return (try? request.supportedRecognitionLanguages()) ?? ["ja-JP", "en-US"]
    }
}
