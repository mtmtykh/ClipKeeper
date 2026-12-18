import AppKit
import WebKit
import UniformTypeIdentifiers
import ClipKeeperCore

/// キー操作の早見表を、今の割り当てで A4 1枚の PDF にする。
/// HTML を画面に出さない WebView で組み、PDF にしてから A4 の大きさに縮める。
@MainActor
final class CheatSheetExporter: NSObject, WKNavigationDelegate {
    /// A4 を CSS の 96dpi で表した大きさ（210mm × 297mm）
    static let pageCSS = CGSize(width: 794, height: 1123)
    /// A4 の PDF の大きさ（ポイント）
    static let a4 = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)

    private var webView: WKWebView?
    private var loaded: CheckedContinuation<Void, Error>?
    private static var running: CheatSheetExporter?

    static func makePDF(settings: AppSettings, snippets: SnippetStore?) async throws -> Data {
        let exporter = CheatSheetExporter()
        running = exporter
        defer { running = nil }
        let folders = ((try? snippets?.folders()) ?? []).map { (uuid: $0.uuid, name: $0.name) }
        return try await exporter.render(CheatSheet.html(settings: settings, snippetFolders: folders))
    }

    /// 保存する場所を聞いて書き出し、プレビューで開く。
    static func exportWithPanel(settings: AppSettings, snippets: SnippetStore?) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = String(localized: "ClipKeeper キー早見表.pdf")
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { @MainActor in
            do {
                let data = try await makePDF(settings: settings, snippets: snippets)
                try data.write(to: url, options: .atomic)
                NSWorkspace.shared.open(url)
            } catch {
                AppLog.error("キー早見表を書き出せませんでした: \(error)")
                Toast.show(String(localized: "キー早見表を書き出せませんでした"), kind: .failure)
            }
        }
    }

    private func render(_ html: String) async throws -> Data {
        let frame = CGRect(origin: .zero, size: Self.pageCSS)
        let view = WKWebView(frame: frame)
        view.navigationDelegate = self
        webView = view
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            loaded = c
            view.loadHTMLString(html, baseURL: nil)
        }
        let config = WKPDFConfiguration()
        config.rect = frame
        let raw = try await view.pdf(configuration: config)
        return Self.fitToA4(raw) ?? raw
    }

    /// 1ページ目を A4 の大きさに縮めて、上にそろえて置く（文字は図形のまま残る）。
    static func fitToA4(_ data: Data) -> Data? {
        guard let provider = CGDataProvider(data: data as CFData), let doc = CGPDFDocument(provider),
              let page = doc.page(at: 1) else { return nil }
        let source = page.getBoxRect(.mediaBox)
        var box = a4
        let out = NSMutableData()
        guard let consumer = CGDataConsumer(data: out as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, [kCGPDFContextTitle: String(localized: "ClipKeeper キー早見表")] as CFDictionary) else { return nil }
        let scale = min(box.width / source.width, box.height / source.height)
        ctx.beginPDFPage(nil)
        ctx.translateBy(x: (box.width - source.width * scale) / 2, y: box.height - source.height * scale)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -source.minX, y: -source.minY)
        ctx.drawPDFPage(page)
        ctx.endPDFPage()
        ctx.closePDF()
        return out as Data
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        MainActor.assumeIsolated {
            loaded?.resume()
            loaded = nil
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        MainActor.assumeIsolated {
            loaded?.resume(throwing: error)
            loaded = nil
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        MainActor.assumeIsolated {
            loaded?.resume(throwing: error)
            loaded = nil
        }
    }
}
