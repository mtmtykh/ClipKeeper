import AppKit
import ImageIO
import SwiftUI
import ClipKeeperCore

/// パネルの開閉、位置、キー操作、貼り付けを受け持つ。
@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    let panel = ClipPanel()
    let model: PanelViewModel
    private(set) var previousApp: NSRunningApplication?
    private var keyMonitor: Any?
    private var clickMonitor: Any?
    private var normalFrame: NSRect?
    /// パネルが閉じたときに呼ぶ（押したまま選ぶ操作の後始末など）。
    var onClose: (() -> Void)?

    /// アプリ全体の部品。パネルの操作は、ここから設定や貼り付けの部品を使う。
    let services: AppServices

    init(services: AppServices) {
        self.services = services
        model = PanelViewModel(store: services.store, snippets: services.snippets, settingsStore: services.settingsStore)
        super.init()
        let host = NSHostingView(rootView: PanelView(model: model, settings: services.settingsStore))
        panel.contentView = host
        panel.delegate = self
        model.onPaste = { [weak self] ids, plain in self?.paste(ids: ids, plain: plain) }
        model.onPasteSnippet = { [weak self] snippet, plain in self?.pasteSnippet(snippet, plain: plain) }
        model.onCommitTemplate = { [weak self] draft in self?.commitTemplate(draft) }
        model.onPasteFile = { [weak self] url in self?.pasteFile(url) }
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() {
        isVisible ? close() : show()
    }

    func show(tab: PanelTab = .history) {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.bundleIdentifier != Bundle.main.bundleIdentifier { previousApp = front }
        model.resetForOpen(tab: tab)
        position()
        // すぐ出して、0.1 秒だけ薄く浮き出させる（反応を遅らせない）
        panel.alphaValue = Motion.reduceMotion ? 1 : 0
        panel.makeKeyAndOrderFront(nil)
        if !Motion.reduceMotion {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.1
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
            }
        }
        model.focusToken += 1
        installMonitors()
    }

    func close() {
        model.setHoldActive(false)
        guard panel.isVisible else { return }
        if model.expanded { setExpanded(false) }
        if services.settings.general.panelPosition == .lastPosition {
            LocalRecords().set(.panelLastOrigin, NSStringFromPoint(panel.frame.origin))
        }
        removeMonitors()
        panel.orderOut(nil)
        onClose?()
    }

    // MARK: - 大きく表示

    func setExpanded(_ on: Bool) {
        guard on != model.expanded else { return }
        if on {
            normalFrame = panel.frame
            let screen = panel.screen ?? NSScreen.main
            guard let visible = screen?.visibleFrame else { return }
            let size = NSSize(width: min(visible.width * 0.85, 1200), height: visible.height * 0.85)
            let frame = NSRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2,
                               width: size.width, height: size.height)
            model.expanded = true
            animateFrame(to: frame)
        } else {
            model.expanded = false
            if let normalFrame { animateFrame(to: normalFrame) }
        }
    }

    /// 窓の大きさを、はね返りのないばねに近い動きで変える。途中でもう一度押されたら、今の位置から向きを変える。
    private func animateFrame(to frame: NSRect) {
        guard !Motion.reduceMotion else { panel.setFrame(frame, display: true); return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.3
            ctx.timingFunction = Motion.springTiming
            ctx.allowsImplicitAnimation = true
            panel.animator().setFrame(frame, display: true)
        }
    }

    /// 一覧が変わったとき、開いていれば読み直す。
    func refreshIfVisible() {
        if panel.isVisible { model.reload() }
    }

    // MARK: - 位置

    private func position() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        var frame = panel.frame
        switch services.settings.general.panelPosition {
        case .cursor:
            frame.origin = NSPoint(x: mouse.x - 20, y: mouse.y - frame.height + 10)
        case .screenCenter:
            frame.origin = NSPoint(x: visible.midX - frame.width / 2, y: visible.midY - frame.height / 2)
        case .lastPosition:
            if let saved = LocalRecords().string(.panelLastOrigin) {
                frame.origin = NSPointFromString(saved)
            } else {
                frame.origin = NSPoint(x: visible.midX - frame.width / 2, y: visible.midY - frame.height / 2)
            }
        }
        // 画面からはみ出さないようにする。
        let target = NSScreen.screens.first { $0.visibleFrame.intersects(frame) }?.visibleFrame ?? visible
        frame.origin.x = min(max(frame.origin.x, target.minX), target.maxX - frame.width)
        frame.origin.y = min(max(frame.origin.y, target.minY), target.maxY - frame.height)
        panel.setFrame(frame, display: false)
    }

    // MARK: - キー操作

    private func installMonitors() {
        removeMonitors()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.panel else { return event }
            return self.handleKey(event)
        }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    private func removeMonitors() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        keyMonitor = nil
        clickMonitor = nil
    }

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        // 日本語入力の変換中は、矢印や Enter を入力のほうへ渡す。
        if let editor = panel.firstResponder as? NSTextView, editor.hasMarkedText() { return event }

        let modifiers = Modifiers(event.modifierFlags.intersection(.deviceIndependentFlagsMask))
        let keyCode = Int(event.keyCode)
        let settings = services.settings

        // 重ねた入力欄が出ている間は、Esc 以外は入力欄へ渡す（Tab で次の欄へ進めるように）。
        if model.overlay != nil {
            if keyCode == KeyCodes.escape {
                model.overlay = nil
                model.focusToken += 1
                return nil
            }
            return event
        }

        // ⌘T のあと: 種類のキーを待っている
        if model.kindPickerActive {
            model.kindPickerActive = false
            if keyCode == KeyCodes.escape { return nil }
            if let kind = settings.kindFilterKeys.kind(for: keyCode) {
                model.kindFilter = kind
            } else {
                NSSound.beep()
            }
            return nil
        }

        // 固定のキー
        switch (keyCode, modifiers) {
        case (KeyCodes.escape, []):
            if model.expanded { setExpanded(false) } else { close() }
            return nil
        case (KeyCodes.down, []):
            model.moveSelection(by: 1); return nil
        case (KeyCodes.up, []):
            model.moveSelection(by: -1); return nil
        case (KeyCodes.down, [.shift]):
            model.moveSelection(by: 1, extend: true); return nil
        case (KeyCodes.up, [.shift]):
            model.moveSelection(by: -1, extend: true); return nil
        case (KeyCodes.pageDown, []):
            model.moveSelection(by: 10); return nil
        case (KeyCodes.pageUp, []):
            model.moveSelection(by: -10); return nil
        case (KeyCodes.comma, [.command]):
            close()
            (NSApp.delegate as? AppDelegate)?.showSettings()
            return nil
        default:
            break
        }

        guard let hit = settings.keyBindings.panelAction(keyCode: keyCode, modifiers: modifiers) else {
            return event
        }
        // 切り替えはどちらの表示でも効く
        switch hit.action {
        case .nextTab:
            model.cycleTab(by: 1)
            return nil
        case .previousTab:
            model.cycleTab(by: -1)
            return nil
        case .nextFolder, .previousFolder:
            if model.tab == .snippets { model.switchFolder(by: hit.action == .nextFolder ? 1 : -1) }
            return nil
        default:
            break
        }
        if model.tab == .snippets {
            return handleSnippetKey(hit, modifiers: modifiers, event: event)
        }
        if model.tab == .files {
            return handleFileKey(hit, modifiers: modifiers, event: event)
        }

        switch hit.action {
        case .paste:
            paste(ids: model.targetIDs, plain: false)
        case .pastePlain:
            paste(ids: model.targetIDs, plain: true)
        case .saveSnippet:
            model.beginSaveSnippet()
        case .edit:
            openEditor()
        case .openURL:
            openSelectedURL()
        case .pasteLaTeX: pasteTransformed(.toLaTeX)
        case .pasteUnicode: pasteTransformed(.toUnicode)
        case .pasteBibTeX: pasteTransformed(.bibtex)
        case .pastePDFRepaired: pasteTransformed(.pdfRepair)
        case .pastePunctuation: pasteTransformed(.punctuation)
        case .pasteUnits: pasteTransformed(.units)
        case .pasteRaw: pasteRaw()
        case .pasteCite: pasteCite()
        case .pasteMarkdownLink: pasteMarkdownLink()
        case .pasteImageText: pasteImageText()
        case .pasteBibFromDOI: pasteBibFromDOI()
        case .pasteNth:
            // 修飾キーなしの数字は、検索欄が空のときだけ貼り付けに使う（数字で検索できるように）。
            if modifiers.isEmpty && !model.query.isEmpty { return event }
            if let n = hit.index, let item = model.item(atVisibleIndex: n) { paste(ids: [item.id], plain: false) }
        case .deleteItem:
            // 検索欄で文字を消す ⌫ と区別するため、修飾キー付きのときだけ項目を消す。
            if modifiers.isEmpty { return event }
            model.deleteSelected()
        case .pin:
            model.togglePin()
        case .filterKind:
            model.kindPickerActive = true
        case .expand:
            // 修飾キーなしのキー（初期値は Space）は、検索欄が空のときだけ使う。
            if modifiers.isEmpty && !model.query.isEmpty { return event }
            setExpanded(!model.expanded)
        default:
            // 第3段階以降の操作。まだ何もしない。
            return event
        }
        return nil
    }

    // MARK: - 貼り付け

    func paste(ids: [Int64], plain: Bool) {
        guard !ids.isEmpty else { return }
        let target = previousApp
        close()
        services.pasteService.paste(itemIDs: ids, plainText: plain, to: target)
    }

    private func handleSnippetKey(_ hit: (action: ActionID, index: Int?), modifiers: Modifiers, event: NSEvent) -> NSEvent? {
        switch hit.action {
        case .paste, .pastePlain:
            if let s = model.selectedSnippet { pasteSnippet(s, plain: hit.action == .pastePlain) }
        case .pasteNth:
            if modifiers.isEmpty && !model.query.isEmpty { return event }
            if let n = hit.index, let s = model.snippet(atVisibleIndex: n) { pasteSnippet(s, plain: false) }
        default:
            return event
        }
        return nil
    }

    private func handleFileKey(_ hit: (action: ActionID, index: Int?), modifiers: Modifiers, event: NSEvent) -> NSEvent? {
        switch hit.action {
        case .paste, .pastePlain:
            if let f = model.selectedFile { pasteFile(f.url) }
        case .pasteNth:
            if modifiers.isEmpty && !model.query.isEmpty { return event }
            if let n = hit.index, let f = model.file(atVisibleIndex: n) { pasteFile(f.url) }
        default:
            return event
        }
        return nil
    }

    func pasteFile(_ url: URL) {
        let target = previousApp
        close()
        services.pasteService.pasteFiles([url], to: target)
    }

    private func openEditor() {
        guard let id = model.selectedID, let item = model.historyItem(id: id),
              let content = EditorContent(item: item, imageURL: services.store.imageURL(for: item)) else {
            NSSound.beep(); return
        }
        let target = previousApp
        close()
        EditorWindowController.show(content, target: target, services: services)
    }

    /// ⌘R: 選んだ URL を既定のブラウザで開く。
    private func openSelectedURL() {
        guard let item = model.selected, item.kind == .url, let url = URL(string: item.preview) else { NSSound.beep(); return }
        close()
        NSWorkspace.shared.open(url)
    }

    /// スニペットを貼る。入力欄のあるテンプレートなら、先に入力欄を出す。
    func pasteSnippet(_ snippet: Snippet, plain: Bool) {
        if snippet.kind == .image {
            guard let url = model.snippetImageURL(snippet) else { return }
            let target = previousApp
            close()
            services.pasteService.pasteImageFile(url, to: target)
            return
        }
        let fields = Template.fields(in: snippet.text)
        if fields.isEmpty {
            pasteRendered(snippet.text, values: [:])
        } else {
            model.overlay = .template(TemplateDraft(snippet: snippet, fields: fields,
                                                    values: fields.map { $0.defaultValue ?? "" }, plain: plain))
        }
    }

    /// パネルの外（フォルダのキーで出した一覧）で選んだスニペットを貼る。
    /// 穴埋めの入力欄があるときだけ、パネルを出して入力欄を聞く。
    func pasteSnippet(_ snippet: Snippet, to target: NSRunningApplication?) {
        if snippet.kind == .image {
            guard let url = services.snippets.imageURL(for: snippet) else { NSSound.beep(); return }
            services.pasteService.pasteImageFile(url, to: target)
            return
        }
        if !Template.fields(in: snippet.text).isEmpty {
            show(tab: .snippets)
            pasteSnippet(snippet, plain: false)
            return
        }
        let clipboard = NSPasteboard.general.string(forType: .string)
        services.pasteService.pasteText(Template.render(snippet.text, values: [:], clipboard: clipboard, locale: Locale.current),
                                        to: target)
    }

    private func commitTemplate(_ draft: TemplateDraft) {
        model.overlay = nil
        var values: [String: String] = [:]
        for (field, value) in zip(draft.fields, draft.values) { values[field.name] = value }
        pasteRendered(draft.snippet.text, values: values)
    }

    private func pasteRendered(_ text: String, values: [String: String]) {
        // {{クリップボード}} は、こちらが書き込む前の中身を使う。
        let clipboard = NSPasteboard.general.string(forType: .string)
        let rendered = Template.render(text, values: values, clipboard: clipboard, locale: Locale.current)
        let target = previousApp
        close()
        services.pasteService.pasteText(rendered, to: target)
    }

    /// 押したまま選ぶ操作で、修飾キーを離したとき。
    /// 押したまま選ぶ途中で押したキーの形で、選んでいる項目を貼る。
    func performHoldAction(_ action: ActionID) {
        switch action {
        case .pasteMarkdownLink: pasteMarkdownLink()
        case .pasteImageText: pasteImageText()
        case .pasteBibFromDOI: pasteBibFromDOI()
        case .pasteLaTeX: pasteTransformed(.toLaTeX)
        case .pasteUnicode: pasteTransformed(.toUnicode)
        case .pasteBibTeX: pasteTransformed(.bibtex)
        case .pastePDFRepaired: pasteTransformed(.pdfRepair)
        case .pastePunctuation: pasteTransformed(.punctuation)
        case .pasteUnits: pasteTransformed(.units)
        case .pasteCite: pasteCite()
        case .pasteRaw: pasteRaw()
        case .pastePlain: paste(ids: model.targetIDs, plain: true)
        default: pasteSelection()
        }
    }

    /// 押したまま選ぶ操作で修飾キーを離したとき。途中でクリックした項目があれば、
    /// キーで動かしていた位置の項目は含めず、クリックした順に貼る。なければ選んでいる項目を貼る。
    func pasteHoldRelease() {
        let ids = model.finishHold()
        if ids.isEmpty { close() } else { paste(ids: ids, plain: false) }
    }

    func pasteSelection() {
        guard let id = model.selectedID else { close(); return }
        paste(ids: [id], plain: false)
    }

    // MARK: - NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        close()
    }
}
