import AppKit
import SwiftUI
import Foundation
import ImageIO
import ClipKeeperCore

/// 画面を出さずに数式の読み取りを試す（離れた所から試験するため）。
/// アプリ自身なのでキーチェーンのキーを確認の画面なしで読める。
///
///   ClipKeeper --selftest-formula expected.tsv [--engine gemini|device|model|local] [--model 名前] [--gap 秒]
///
/// 各行: 画像のパス<TAB>期待する LaTeX。結果は標準出力に出す。
enum SelfTest {
    /// --preview-toast の文の頭の「success:」「failure:」を見て、種類と文に分ける。
    static func toastKind(_ m: String) -> Toast.Kind {
        m.hasPrefix("success:") ? .success : m.hasPrefix("failure:") ? .failure : .info
    }

    static func toastText(_ m: String) -> String {
        for p in ["success:", "failure:"] where m.hasPrefix(p) { return String(m.dropFirst(p.count)) }
        return m
    }

    static func runIfRequested() {
        let args = CommandLine.arguments
        // --selftest-ocr 画像: 段落を見分けて組み立てた文を出す（⌃O で貼る文と同じ）
        if let i = args.firstIndex(of: "--selftest-ocr"), i + 1 < args.count {
            let url = URL(fileURLWithPath: args[i + 1])
            let text = (try? TextRecognizer.recognizeParagraphs(fileAt: url, level: .accurate, languages: ["ja-JP", "en-US"])) ?? "(読めない)"
            print(text)
            exit(0)
        }
        // --export-cheatsheet 出力.pdf: 今の設定でキー早見表の PDF を書き出す
        if let i = args.firstIndex(of: "--export-cheatsheet"), i + 1 < args.count {
            let out = URL(fileURLWithPath: args[i + 1])
            _ = NSApplication.shared
            MainActor.assumeIsolated {
                let store = SettingsStore(url: AppPaths.settings)
                Task { @MainActor in
                    do {
                        let data = try await CheatSheetExporter.makePDF(settings: store.settings, snippets: nil)
                        try data.write(to: out)
                        print("書き出しました: \(out.path)（\(data.count) バイト）")
                    } catch {
                        print("書き出せませんでした: \(error)")
                    }
                    exit(0)
                }
            }
            NSApplication.shared.run()
        }
        // --preview-settings 出力.png [standard|large|extraLarge]: 「一般」のページを画面に出さずに描く
        if let i = args.firstIndex(of: "--preview-settings"), i + 1 < args.count {
            let out = URL(fileURLWithPath: args[i + 1])
            let sizeName = i + 2 < args.count && !args[i + 2].hasPrefix("-") ? args[i + 2] : nil
            _ = NSApplication.shared
            MainActor.assumeIsolated {
                let store = SettingsStore(url: FileManager.default.temporaryDirectory.appendingPathComponent("preview-settings.json"))
                if let sizeName, let size = SettingsTextSize(rawValue: sizeName) { store.settings.general.settingsTextSize = size }
                let view: AnyView = args.contains("--keyguide")
                    ? AnyView(GeminiKeyGuide().font(.system(size: store.settings.general.settingsTextSize.body)).frame(width: 900, height: 760))
                    : AnyView(SettingsRootView(store: store, initialPage: args.firstIndex(of: "--page")
                        .flatMap { $0 + 1 < args.count ? SettingsPage(rawValue: args[$0 + 1]) : nil } ?? .general)
                        .frame(width: 900, height: 760))
                let host = NSHostingView(rootView: view)
                host.frame = NSRect(x: 0, y: 0, width: 900, height: 760)
                let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                window.contentView = host
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.8))
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: out)
                }
            }
            exit(0)
        }
        // --preview-snippet-editor 出力.png [folder|snippet|template|none]: スニペットの編集画面を、見本のデータで描く
        if let i = args.firstIndex(of: "--preview-snippet-editor"), i + 1 < args.count {
            let out = URL(fileURLWithPath: args[i + 1])
            let pick = i + 2 < args.count ? args[i + 2] : "template"
            _ = NSApplication.shared
            MainActor.assumeIsolated {
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("preview-snippets-\(UUID().uuidString)")
                guard let db = try? AppDatabase.inMemory() else { exit(1) }
                let store = SnippetStore(database: db, imagesDirectory: dir)
                let code = try? store.createFolder(name: "code")
                let mail = try? store.createFolder(name: String(localized: "定型文"))
                _ = try? store.createFolder(name: "emoji")
                var picked: SnippetOutline.Node?
                if let id = code?.id {
                    _ = try? store.createText(folderId: id, title: "ipynb header", text: "# %%\nimport numpy as np")
                    _ = try? store.createText(folderId: id, title: "dem に移動", text: "cd ~/dem")
                }
                if let id = mail?.id {
                    let t = try? store.createText(folderId: id, title: String(localized: "打ち合わせのお礼"),
                                                  text: "{{宛名:田中}} 様\n\n{{日付:M月d日}} の打ち合わせでは、ありがとうございました。\n{{用件}}について、改めてご連絡いたします。")
                    _ = try? store.createText(folderId: id, title: String(localized: "署名"), text: "研究室 {{日付}}")
                    if pick == "template" || pick == "snippet" { picked = t?.id.map { .snippet($0) } }
                    if pick == "folder" { picked = .folder(id) }
                }
                let settings = SettingsStore(url: FileManager.default.temporaryDirectory.appendingPathComponent("preview-snippet-settings.json"))
                if let uuid = mail?.uuid {
                    settings.settings.keyBindings.setSnippetFolderShortcut(Shortcut(keyCode: KeyCodes.e, modifiers: [.control]), uuid: uuid)
                }
                let model = SnippetEditorModel(store: store, settingsStore: settings)
                model.selection = picked
                let host = NSHostingView(rootView: SnippetEditorView(model: model).frame(width: 860, height: 580))
                host.frame = NSRect(x: 0, y: 0, width: 860, height: 580)
                let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                window.contentView = host
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.8))
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: out)
                }
            }
            exit(0)
        }
        // --preview-toast 文…: トーストだけを出して見た目を確かめる（前に出ているアプリは変えない）
        // 文の頭に success: か failure: を付けると、その種類で出す
        if let i = args.firstIndex(of: "--preview-toast") {
            let messages = Array(args[(i + 1)...])
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            MainActor.assumeIsolated {
                for (n, m) in messages.enumerated() {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2 + Double(n) * 1.5) { MainActor.assumeIsolated { Toast.show(Self.toastText(m), kind: Self.toastKind(m)) } }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 + Double(messages.count) * 1.5 + 1.0) { exit(0) }
            app.run()
        }
        guard let i = args.firstIndex(of: "--selftest-formula"), i + 1 < args.count else { return }
        func value(_ name: String) -> String? {
            guard let j = args.firstIndex(of: name), j + 1 < args.count else { return nil }
            return args[j + 1]
        }
        let tsv = args[i + 1]
        let engine = value("--engine") ?? "gemini"
        let settings = SettingsIO.load(from: AppPaths.settings)
        let model = value("--model") ?? settings.academic.geminiModel
        let gap = Double(value("--gap") ?? "0") ?? 0
        Task {
            await run(tsv: tsv, engine: engine, model: model, gap: gap)
            exit(0)
        }
        dispatchMain()
    }

    /// 同じ意味の別の書き方をそろえて比べる
    static func norm(_ s: String) -> String { LatexEquivalence.key(s) }

    static func run(tsv: String, engine: String, model: String, gap: Double) async {
        guard let text = try? String(contentsOfFile: tsv, encoding: .utf8) else { print("読めない: \(tsv)"); return }
        let dir = (tsv as NSString).deletingLastPathComponent
        let key = SecretStore.get(SecretStore.geminiAccount) ?? ""
        if engine == "gemini" && key.isEmpty { print("Gemini のキーがありません"); return }
        var ok = 0, total = 0, fallbacks = 0, failures = 0
        var times: [Int] = []
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            let path = parts[0].hasPrefix("/") ? parts[0] : dir + "/" + parts[0]
            guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { print("読めない画像: \(path)"); continue }
            let t0 = Date()
            var got = "nil", note = ""
            switch engine {
            case "gemini":
                let png = (try? Data(contentsOf: URL(fileURLWithPath: path))) ?? Data()
                do {
                    let r = try await GeminiFormula.recognizeRobust(png: png, apiKey: key, models: GeminiFormula.modelChain(primary: model))
                    GeminiUsage.increment()
                    got = r.latex
                    note = r.log.joined(separator: " → ")
                    if r.log.count > 1 { fallbacks += 1 }
                } catch let f as GeminiFormula.RobustFailure {
                    failures += 1
                    note = "失敗: " + f.log.joined(separator: " → ")
                    got = await FormulaReader.onDevice(image, note: nil).result?.latex ?? "nil"
                    note += "（Mac で読んだ）"
                } catch {
                    failures += 1
                    note = "失敗: \(error)"
                }
            case "model":
                got = await FormulaModel.shared?.recognize(image) ?? "nil"
            case "local":
                got = await FormulaReader.local(image)?.latex ?? "nil"
            default:
                got = await FormulaReader.onDevice(image, note: nil).result?.latex ?? "nil"
            }
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            times.append(ms)
            total += 1
            let good = norm(got) == norm(parts[1])
            if good { ok += 1 }
            print(good ? "✓" : "✗", String(format: "%6dms", ms), parts[1], "→", got, note.isEmpty ? "" : "[\(note)]")
            fflush(stdout)
            if gap > 0 { try? await Task.sleep(nanoseconds: UInt64(gap * 1e9)) }
        }
        times.sort()
        let median = times.isEmpty ? 0 : times[times.count / 2]
        print("正解 \(ok)/\(total)  別のモデルや送り直し \(fallbacks)  Gemini で読めず \(failures)  中央値 \(median)ms  最大 \(times.last ?? 0)ms")
    }
}
