import AppKit
import ImageIO
import SwiftUI
import ClipKeeperCore

/// パネルの「研究向けの変換」と、v2 で足した貼り方。
extension PanelController {
    // MARK: - 研究向けの変換

    /// 選んだ項目の文（複数なら区切りでつないだもの）。
    func selectedTexts() -> [ClipItem] {
        let items = (try? services.store.items(ids: model.targetIDs)) ?? []
        return items.filter { $0.kind != .image }
    }

    /// 変換して貼る。履歴はそのまま。
    func pasteTransformed(_ transform: TextTransform) {
        // 画像の項目で LaTeX / Unicode を選んだら、画像の中の数式を読んで貼る（試作）。
        if transform == .toLaTeX || transform == .toUnicode, let id = model.selectedID,
           let item = model.historyItem(id: id), item.kind == .image {
            pasteFormula(from: item, latex: transform == .toLaTeX)
            return
        }
        let items = selectedTexts()
        guard !items.isEmpty else { NSSound.beep(); return }
        let settings = services.settings
        do {
            let parts = try items.map { try transform.apply($0.text, settings: settings.academic) }
            let target = previousApp
            close()
            services.pasteService.pasteText(parts.joined(separator: settings.general.multiPasteSeparator), to: target)
            if transform == .toLaTeX || transform == .toUnicode {
                OfficeFormulaHint.afterPasting(latex: transform == .toLaTeX, to: target)
            }
        } catch {
            NSSound.beep()
            Toast.show(String(localized: "BibTeX として読めませんでした"), kind: .failure)
        }
    }

    /// 履歴の画像の中の数式を読んで、LaTeX か Unicode で貼る。読んだ結果は履歴にも入れる。
    func pasteFormula(from item: ClipItem, latex: Bool) {
        guard let url = services.store.imageURL(for: item),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { NSSound.beep(); return }
        let target = previousApp
        close()
        Task { @MainActor in
            let outcome = await FormulaReader.read(image, settingsStore: services.settingsStore)
            guard let result = outcome.result else {
                NSSound.beep()
                Toast.show(String(localized: "数式を読み取れませんでした"), kind: .failure)
                return
            }
            let academic = services.settings.academic
            let text = latex ? academic.formulaDelimiter.wrap(result.latex) : result.unicode
            let other = latex ? result.unicode : academic.formulaDelimiter.wrap(result.latex)
            services.pasteService.pasteText(text, to: target)
            OfficeFormulaHint.afterPasting(latex: latex, to: target)
            if let r = try? services.store.record(.text(text), source: SourceApp(bundleID: Bundle.main.bundleIdentifier, name: String(localized: "画像の数式")),
                                                  temporary: services.settings.history.temporaryMode) {
                try? services.store.saveRaw(clipID: r.id, rawText: other)
                try? services.store.saveFormula(clipID: r.id, latex: result.latex, unicode: result.unicode)
                services.onHistoryChanged?()
            }
            if let note = outcome.note { Toast.show(note, kind: .info) }
        }
    }

    // MARK: - v2

    /// URL を [題名](URL) で貼る。複数なら改行でつなぐ。
    func pasteMarkdownLink() {
        let items = ((try? services.store.items(ids: model.targetIDs)) ?? []).filter { $0.kind == .url }
        guard !items.isEmpty else { NSSound.beep(); return }
        let meta = (try? services.store.urlMeta(clipIDs: items.compactMap(\.id))) ?? [:]
        let text = items.map { LinkFormat.markdown(url: $0.text, title: $0.id.flatMap { meta[$0]?.title }) }.joined(separator: "\n")
        let target = previousApp
        close()
        services.pasteService.pasteText(text, to: target)
    }

    /// 画像の中から読み取ってある文字を貼る。
    /// 画像の中の文字を貼る。貼る直前に読み直し、文字の位置から段落を見分ける
    /// （見た目の行の終わりではつなげ、段落の終わりと見出しのあとで改行する）。
    func pasteImageText() {
        guard let id = model.selectedID, let item = model.historyItem(id: id), item.kind == .image else { NSSound.beep(); return }
        let store = services.store
        let url = store.imageURL(for: item)
        let languages = services.settings.ocr.languages
        let stored = (try? store.ocrText(clipID: id)) ?? nil
        let target = previousApp
        close()
        Task { @MainActor in
            let fresh = await Task.detached(priority: .userInitiated) {
                url.flatMap { try? TextRecognizer.recognizeParagraphs(fileAt: $0, level: .accurate, languages: languages) }
            }.value
            let text = [fresh, stored.map { PDFTextRepair.repair($0) }]
                .compactMap { $0 }
                .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            guard let text else {
                NSSound.beep()
                Toast.show(String(localized: "この画像からは文字を読み取れませんでした"), kind: .failure)
                return
            }
            services.pasteService.pasteText(text, to: target)
        }
    }

    /// 選んだ文の DOI や arXiv の番号から BibTeX を取り、整えて貼る。
    func pasteBibFromDOI() {
        let settings = services.settings
        guard settings.url.fetchBibTeX else {
            NSSound.beep()
            Toast.show(String(localized: "設定で「DOI や arXiv の番号から BibTeX を取る」がオフです"), kind: .info)
            return
        }
        let refs = DOI.find(in: selectedTexts().map(\.text).joined(separator: "\n"))
        guard !refs.isEmpty else {
            NSSound.beep()
            Toast.show(String(localized: "DOI や arXiv の番号が見つかりませんでした"), kind: .failure)
            return
        }
        let target = previousApp
        close()
        Toast.show(String(localized: "文献の情報を取っています…"), kind: .info)
        Task { @MainActor in
            var entries: [String] = []
            var failed = 0
            for ref in refs.prefix(20) {
                do {
                    let raw = try await DOI.fetchBibTeX(for: ref)
                    entries.append((try? BibTeX.normalize(raw, options: settings.academic.bib)) ?? raw)
                } catch {
                    failed += 1
                    AppLog.error("BibTeX を取れませんでした（\(ref.doi)）: \(error)")
                }
            }
            guard !entries.isEmpty else {
                NSSound.beep()
                Toast.show(String(localized: "文献の情報を取れませんでした"), kind: .failure)
                return
            }
            services.pasteService.pasteText(entries.joined(separator: "\n\n"), to: target)
            if failed > 0 { Toast.show(String(localized: "\(failed) 件は取れませんでした"), kind: .failure) }
        }
    }

    /// 自動整形や数式の読み取りの前の文を貼る。なければ今の文。
    func pasteRaw() {
        guard let id = model.selectedID, let item = model.historyItem(id: id), item.kind != .image else { NSSound.beep(); return }
        let raw = (try? services.store.rawText(clipID: id)) ?? nil
        let target = previousApp
        close()
        services.pasteService.pasteText(raw ?? item.text, to: target)
    }

    /// 本文の「著者 (年)」から、.bib の引用キーを探して \cite{…} を貼る。
    func pasteCite() {
        let items = selectedTexts()
        guard !items.isEmpty else { NSSound.beep(); return }
        let settings = services.settings.academic
        guard let library = CitationLibrary.shared.entries(for: settings) else {
            NSSound.beep()
            Toast.show(String(localized: "設定の「研究向け」で .bib ファイルを選んでください"), kind: .info)
            return
        }
        let found = BibTeX.findCitations(in: items.map(\.text).joined(separator: "\n"), library: library)
        guard !found.isEmpty else {
            NSSound.beep()
            Toast.show(String(localized: "合う文献が見つかりませんでした"), kind: .failure)
            return
        }
        let target = previousApp
        close()
        services.pasteService.pasteText(BibTeX.citeCommand(found.map(\.key), command: settings.citeCommand), to: target)
    }

    /// ⌘E: 選んだ項目の編集画面を開く。元の項目は残す。
}
