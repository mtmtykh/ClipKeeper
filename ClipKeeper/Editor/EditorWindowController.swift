import AppKit
import SwiftUI
import ClipKeeperCore

/// 編集する中身。元の項目は残し、編集したものは新しく貼るか保存する。
enum EditorContent {
    case text(String)
    case image(Data)
    case color(ColorParser.RGBA)

    init?(item: ClipItem, imageURL: URL?) {
        switch item.kind {
        case .text, .url:
            self = .text(item.text)
        case .color:
            guard let c = ColorParser.parse(item.text) else { self = .text(item.text); return }
            self = .color(c)
        case .image:
            guard let url = imageURL, let data = try? Data(contentsOf: url) else { return nil }
            self = .image(data)
        case .file:
            // 画像のファイルなら画像として、ほかは場所の文字として編集する。
            if item.fileURLs.count == 1, let data = try? Data(contentsOf: item.fileURLs[0]), ImageEditing.load(data) != nil {
                self = .image(data)
            } else {
                self = .text(item.text)
            }
        }
    }

    /// 今のクリップボードの中身から作る（⌘C の2回押し用）。
    static func fromPasteboard(_ pb: NSPasteboard) -> EditorContent? {
        guard let capture = PasteboardReader.capture(from: PasteboardReader.readRaw(from: pb)) else { return nil }
        switch capture.kind {
        case .image: return capture.imageData.map { .image($0) }
        case .color: return ColorParser.parse(capture.text).map { .color($0) }
        case .file:
            let urls = capture.text.split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
            if urls.count == 1, let data = try? Data(contentsOf: urls[0]), ImageEditing.load(data) != nil { return .image(data) }
            return .text(capture.text)
        default: return .text(capture.text)
        }
    }
}

/// 編集画面の窓。前に出ているアプリを切り替えずに、いつも一番手前に出て文字を受け取れるパネルにする
/// （⌘C の2回押しは裏で受けるので、ふつうの窓ではアプリを前に出せず、ほかの窓の後ろに隠れることがあった）。
final class EditorPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 720, height: 560),
                   styleMask: [.titled, .closable, .resizable, .miniaturizable, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = false
        minSize = NSSize(width: 480, height: 360)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    /// 開いている編集画面（いつも 1 つだけ）。
    private static var current: EditorWindowController?
    private var target: NSRunningApplication?
    private let services: AppServices

    /// 編集画面を出す。すでに開いていれば、新しく開かずに中身を差し替えて手前に出す。
    static func show(_ content: EditorContent, target: NSRunningApplication?, services: AppServices) {
        let controller = current ?? EditorWindowController(services: services)
        current = controller
        controller.target = target
        controller.setContent(content)
        controller.bringToFront()
    }

    private init(services: AppServices) {
        self.services = services
        let window = EditorPanel()
        window.title = String(localized: "編集")
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    private func setContent(_ content: EditorContent) {
        let view = EditorRootView(content: content, editorSettings: services.settings.editor, actions: EditorActions(
            paste: { [weak self] output in self?.finish(output, paste: true) },
            save: { [weak self] output in self?.finish(output, paste: false) },
            cancel: { [weak self] in self?.close() }))
        // 前の中身の状態（切り抜きの途中など）を残さないよう、作り直す
        window?.contentViewController = NSHostingController(rootView: view)
    }

    private func bringToFront() {
        guard let window else { return }
        window.orderFrontRegardless()
        window.makeKey()
    }

    required init?(coder: NSCoder) { nil }

    func windowWillClose(_ notification: Notification) {
        if Self.current === self { Self.current = nil }
    }

    private func finish(_ output: EditorOutput, paste: Bool) {
        if paste {
            close()
            switch output {
            case .text(let s): services.pasteService.pasteText(s, to: target)
            case .image(let data, let type): services.pasteService.pasteImageData(data, type: type, to: target)
            }
        } else {
            let capture: ClipCapture?
            switch output {
            case .text(let s): capture = ColorParser.isColor(s) ? .color(s) : (PasteboardReader.isSingleURL(s) ? .url(s) : .text(s))
            case .image(let data, _): capture = ClipCapture.image(sourceData: data)
            }
            guard let capture else { NSSound.beep(); return }
            do {
                try services.store.record(capture, source: SourceApp(bundleID: Bundle.main.bundleIdentifier, name: String(localized: "編集")),
                                          temporary: services.settings.history.temporaryMode)
                services.onHistoryChanged?()
                Toast.show(String(localized: "新しい履歴として保存しました"), kind: .success)
                close()
            } catch {
                AppLog.error("編集結果の保存に失敗: \(error)")
                NSSound.beep()
            }
        }
    }
}

enum EditorOutput {
    case text(String)
    /// 画像のデータと、その形式（UTType の識別子）。
    case image(Data, String)
}

struct EditorActions {
    let paste: (EditorOutput) -> Void
    let save: (EditorOutput) -> Void
    let cancel: () -> Void
}

struct EditorRootView: View {
    let content: EditorContent
    /// 最初に選んでおく形式や品質。
    let editorSettings: EditorSettings
    let actions: EditorActions

    var body: some View {
        switch content {
        case .text(let s): TextEditorPane(original: s, actions: actions)
        case .image(let d): ImageEditorPane(original: d, settings: editorSettings, actions: actions)
        case .color(let c): ColorEditorPane(original: c, format: editorSettings.colorFormat, actions: actions)
        }
    }
}

/// 下に並べる「貼り付け」「新しい履歴として保存」。
struct EditorButtons: View {
    let actions: EditorActions
    let output: () -> EditorOutput?
    var extra: AnyView? = nil

    var body: some View {
        HStack {
            if let extra { extra }
            Spacer()
            Button("やめる") { actions.cancel() }.keyboardShortcut(.cancelAction)
            Button("新しい履歴として保存") { if let o = output() { actions.save(o) } }
                .keyboardShortcut("s", modifiers: .command)
            Button("貼り付け") { if let o = output() { actions.paste(o) } }
                .keyboardShortcut(.defaultAction)
        }
        .padding(12)
    }
}

// MARK: - テキスト

struct TextEditorPane: View {
    let original: String
    let actions: EditorActions
    @State private var text: String

    init(original: String, actions: EditorActions) {
        self.original = original
        self.actions = actions
        _text = State(initialValue: original)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("前後の空白を除く") { text = TextTransforms.trim(text) }
                Button("改行を除く") { text = TextTransforms.removeNewlines(text) }
                Button("全角→半角") { text = TextTransforms.toHalfwidth(text) }
                Button("半角→全角") { text = TextTransforms.toFullwidth(text) }
                Spacer()
                Button("元に戻す") { text = original }.disabled(text == original)
            }
            .padding(10)
            TextEditor(text: $text)
                .font(.system(size: 13))
                .padding(.horizontal, 10)
            HStack {
                Text("\(text.count) 文字").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 12).padding(.top, 6)
            EditorButtons(actions: actions, output: { .text(text) })
        }
        .frame(minWidth: 560, minHeight: 400)
    }
}
