import AppKit
import ScreenCaptureKit
import ClipKeeperCore

/// ⌃⌘S: 画面の範囲を選び、その中の文字を読み取ってコピーし、履歴にも入れる。
/// 離すときに ⇧ を押していれば画像として、⌥ を押していれば数式（LaTeX）としてコピーする。
@MainActor
final class ScreenTextCapture {
    enum Mode { case text, image, formula }
    private var selector: RegionSelector?
    /// アプリ全体の部品（AppServices が自分を渡す。AppServices のほうが長く生きる）。
    private unowned let services: AppServices

    init(services: AppServices) {
        self.services = services
    }

    func start(forced: Mode? = nil) {
        guard selector == nil else { return }
        guard Permissions.isGranted(.screenRecording) else {
            PermissionPrompter.explain(.screenRecording, force: true)
            return
        }
        let ocr = services.settings.ocr
        DispatchQueue.global(qos: .userInitiated).async {
            TextRecognizer.prewarm(level: ocr.level, languages: ocr.languages)
            MathRecognizer.preload()
        }
        let selector = RegionSelector(hint: forced == .formula ? String(localized: "数式の範囲をドラッグで選んでください（Esc でやめる）") : nil) { [weak self] rect, flags in
            self?.selector = nil
            guard let rect else { return }
            let mode: Mode = forced ?? (flags.contains(.option) ? .formula : flags.contains(.shift) ? .image : .text)
            self?.capture(rect, mode: mode)
        }
        self.selector = selector
        selector.begin()
    }

    /// rect は画面の座標（左下が原点の AppKit の座標）。
    private func capture(_ rect: NSRect, mode: Mode) {
        let settings = services.settings.ocr
        // ScreenCaptureKit は左上が原点なので変換する。
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        let cgRect = CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
        Task { @MainActor in
            do {
                // 選ぶための重ねた画面が消えるのを待つ。
                try await Task.sleep(for: .milliseconds(120))
                let image = try await SCScreenshotManager.captureImage(in: cgRect)
                switch mode {
                case .text:
                    let repair = services.settings.academic.repairScreenText
                    let text = try await Task.detached(priority: .userInitiated) {
                        // 直す設定なら、文字の位置から段落を見分け、見た目の行の終わりではつなげる
                        repair ? try TextRecognizer.recognizeParagraphs(image, level: settings.level, languages: settings.languages)
                               : try TextRecognizer.recognize(image, level: settings.level, languages: settings.languages)
                    }.value
                    self.deliver(text)
                case .image:
                    self.deliverImage(image)
                case .formula:
                    let result = await FormulaReader.read(image, settingsStore: services.settingsStore)
                    self.deliverFormula(result.result, note: result.note)
                }
            } catch {
                AppLog.error("画面の文字の読み取りに失敗: \(error)")
                NSSound.beep()
            }
        }
    }

    private func deliverImage(_ image: CGImage) {
        guard let png = ImageEditing.encode(image, format: .png, quality: 1) else { NSSound.beep(); return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.declareTypes([.png, PasteboardReader.ownMarkerType], owner: nil)
        pb.setData(png, forType: .png)
        pb.setData(Data(), forType: PasteboardReader.ownMarkerType)
        services.monitor.skipCurrentChange()
        if let capture = ClipCapture.image(sourceData: png) {
            try? services.store.record(capture, source: SourceApp(bundleID: Bundle.main.bundleIdentifier, name: String(localized: "画面の範囲")),
                                       temporary: services.settings.history.temporaryMode)
            services.onHistoryChanged?()
            services.ocr.kick()
        }
        Toast.show(String(localized: "画像をコピーしました"), kind: .success)
    }

    /// 数式を、設定した形（LaTeX か記号の文字）でコピーする。もう一方の形は Raw として残す（⌃R で貼れる）。
    private func deliverFormula(_ result: MathRecognizer.Result?, note: String? = nil) {
        guard let result else {
            NSSound.beep()
            Toast.show(String(localized: "数式を読み取れませんでした"), kind: .failure)
            return
        }
        let academic = services.settings.academic
        // 今前に出ているアプリ（数式を貼りたい先のことが多い）に合う形をコピーする。
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let latexMain = academic.formulaOutput(forTarget: front) == .latex
        let main = latexMain ? academic.formulaDelimiter.wrap(result.latex) : result.unicode
        let other = latexMain ? result.unicode : academic.formulaDelimiter.wrap(result.latex)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.declareTypes([.string, PasteboardReader.ownMarkerType], owner: nil)
        pb.setString(main, forType: .string)
        pb.setData(Data(), forType: PasteboardReader.ownMarkerType)
        services.monitor.skipCurrentChange()
        do {
            let r = try services.store.record(.text(main), source: SourceApp(bundleID: Bundle.main.bundleIdentifier, name: String(localized: "画面の数式")),
                                              temporary: services.settings.history.temporaryMode)
            try services.store.saveRaw(clipID: r.id, rawText: other)
            try services.store.saveFormula(clipID: r.id, latex: result.latex, unicode: result.unicode)
            services.onHistoryChanged?()
        } catch {
            AppLog.error("数式の記録に失敗: \(error)")
        }
        let unsure = result.confidence < 0.75 ? String(localized: "（自信なし）") : ""
        Toast.show(String(localized: "\(main) をコピーしました\(unsure)") + (note.map { "\n" + $0 } ?? ""), kind: .success)
    }

    private func deliver(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            NSSound.beep()
            Toast.show(String(localized: "文字が見つかりませんでした"), kind: .failure)
            return
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.declareTypes([.string, PasteboardReader.ownMarkerType], owner: nil)
        pb.setString(trimmed, forType: .string)
        pb.setData(Data(), forType: PasteboardReader.ownMarkerType)
        services.monitor.skipCurrentChange()
        do {
            try services.store.record(.text(trimmed),
                                      source: SourceApp(bundleID: Bundle.main.bundleIdentifier, name: String(localized: "画面の文字")),
                                      temporary: services.settings.history.temporaryMode)
            services.onHistoryChanged?()
        } catch {
            AppLog.error("読み取った文字の記録に失敗: \(error)")
        }
        Toast.show(String(localized: "\(trimmed.count) 文字をコピーしました"), kind: .success)
    }
}

/// 画面ごとに半透明の板を重ね、ドラッグで範囲を選ばせる。Esc でやめる。
@MainActor
final class RegionSelector {
    private var windows: [NSWindow] = []
    private let completion: (NSRect?, NSEvent.ModifierFlags) -> Void
    private let hint: String?
    private var finished = false
    private var keyMonitor: Any?
    /// 選ぶ前に前に出ていたアプリ（終わったら戻す）
    private var previousApp: NSRunningApplication?
    /// 選ぶ間だけ隠す、このアプリのほかの窓（設定など）
    private var hiddenWindows: [NSWindow] = []

    init(hint: String? = nil, completion: @escaping (NSRect?, NSEvent.ModifierFlags) -> Void) {
        self.hint = hint
        self.completion = completion
    }

    func begin() {
        // 範囲を選ぶには、このアプリを前に出す必要がある。そのとき設定などの窓まで前に出てこないよう、選ぶ間は隠す。
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        hiddenWindows = NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.titled) }
        for w in hiddenWindows { w.orderOut(nil) }
        for screen in NSScreen.screens {
            let window = SelectionWindow(screen: screen, hint: hint) { [weak self] rect, flags in self?.finish(rect, flags: flags) }
            windows.append(window)
            window.orderFrontRegardless()
        }
        NSApp.activate()
        windows.first?.makeKey()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == UInt16(KeyCodes.escape) { self?.finish(nil, flags: []); return nil }
            return event
        }
        NSCursor.crosshair.push()
    }

    private func finish(_ rect: NSRect?, flags: NSEvent.ModifierFlags) {
        guard !finished else { return }
        finished = true
        NSCursor.pop()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        for w in windows { w.orderOut(nil) }
        windows.removeAll()
        // 隠した窓を戻し、前に出ていたアプリを前へ戻す（このアプリの窓が手前に残らないように）
        for w in hiddenWindows { w.orderFront(nil) }
        hiddenWindows.removeAll()
        if let previousApp { previousApp.activate() }
        completion(rect.flatMap { $0.width >= 4 && $0.height >= 4 ? $0 : nil }, flags)
    }
}

private final class SelectionWindow: NSWindow {
    init(screen: NSScreen, hint: String?, onSelect: @escaping (NSRect?, NSEvent.ModifierFlags) -> Void) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        level = .screenSaver
        ignoresMouseEvents = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        contentView = SelectionView(hint: hint, onSelect: onSelect)
        setFrame(screen.frame, display: false)
    }
    override var canBecomeKey: Bool { true }
}

private final class SelectionView: NSView {
    private var start: NSPoint?
    private var current: NSPoint?
    private let onSelect: (NSRect?, NSEvent.ModifierFlags) -> Void
    private let hint: String?

    init(hint: String?, onSelect: @escaping (NSRect?, NSEvent.ModifierFlags) -> Void) {
        self.onSelect = onSelect
        self.hint = hint
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
        current = start
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        current = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let rect = selection, let window else { onSelect(nil, []); return }
        onSelect(window.convertToScreen(rect), event.modifierFlags)
    }

    private var selection: NSRect? {
        guard let start, let current else { return nil }
        return NSRect(x: min(start.x, current.x), y: min(start.y, current.y),
                      width: abs(start.x - current.x), height: abs(start.y - current.y))
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.25).setFill()
        bounds.fill()
        if let rect = selection {
            NSColor.clear.setFill()
            rect.fill(using: .copy)
            NSColor.systemBlue.setStroke()
            let path = NSBezierPath(rect: rect)
            path.lineWidth = 1.5
            path.stroke()
        } else {
            let text = (hint ?? String(localized: "読み取る範囲をドラッグで選んでください（離すとき ⇧ で画像、⌥ で数式。Esc でやめる）")) as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 18, weight: .medium), .foregroundColor: NSColor.white]
            let size = text.size(withAttributes: attrs)
            text.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2), withAttributes: attrs)
        }
    }
}

/// 画面の下に短く出す知らせ。すりガラスの上に、知らせの種類のしるしと文を出す。
/// 下から浮き上がって出て、同じ道を下がって消える。続けて出たときは消さずに中身だけを替える。
@MainActor
enum Toast {
    private static var window: NSWindow?
    private static var hideWork: DispatchWorkItem?

    enum Kind { case info, success, failure }

    /// 知らせを出す。種類（しるし）は呼ぶ側が決める。
    static func show(_ message: String, kind: Kind) {
        hideWork?.cancel()
        let content = makeContent(message, kind: kind)
        let size = content.fittingSize
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let frame = NSRect(x: visible.midX - size.width / 2, y: visible.minY + 80, width: size.width, height: size.height)

        if let w = window, w.isVisible, w.alphaValue > 0.5 {
            // 出ている最中なら、出し直さずに中身と大きさだけを替える
            w.contentView = content
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = Motion.reduceMotion ? 0 : 0.2
                ctx.timingFunction = Motion.springTiming
                w.animator().setFrame(frame, display: true)
            }
        } else {
            let w = window ?? makeWindow()
            window = w
            w.contentView = content
            if Motion.reduceMotion {
                w.setFrame(frame, display: true)
                w.alphaValue = 0
                w.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { $0.duration = 0.15; w.animator().alphaValue = 1 }
            } else {
                w.setFrame(frame.offsetBy(dx: 0, dy: -10), display: true)
                w.alphaValue = 0
                w.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.28
                    ctx.timingFunction = Motion.springTiming
                    w.animator().setFrame(frame, display: true)
                    w.animator().alphaValue = 1
                }
            }
        }
        // 読み終えるだけの時間を出しておく（長い文ほど長く）
        let seconds = min(max(1.4 + Double(message.count) * 0.045, 1.6), 5)
        let work = DispatchWorkItem { hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private static func hide() {
        guard let w = window, w.isVisible else { return }
        let end = w.frame.offsetBy(dx: 0, dy: Motion.reduceMotion ? 0 : -8)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            w.animator().setFrame(end, display: true)
            w.animator().alphaValue = 0
        }, completionHandler: {
            MainActor.assumeIsolated {
                if w.alphaValue < 0.01 { w.orderOut(nil) }
            }
        })
    }

    private static func makeWindow() -> NSWindow {
        let w = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.level = .statusBar
        w.ignoresMouseEvents = true
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        return w
    }

    private static func makeContent(_ message: String, kind: Kind) -> NSView {
        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 12
        effect.layer?.cornerCurve = .continuous
        effect.layer?.masksToBounds = true

        let symbol: String, tint: NSColor
        switch kind {
        case .success: symbol = "checkmark.circle.fill"; tint = .systemGreen
        case .failure: symbol = "exclamationmark.triangle.fill"; tint = .systemOrange
        case .info: symbol = "info.circle.fill"; tint = .secondaryLabelColor
        }
        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        icon.symbolConfiguration = .init(pointSize: 15, weight: .semibold)
        icon.contentTintColor = tint

        let label = NSTextField(wrappingLabelWithString: message)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .labelColor
        label.preferredMaxLayoutWidth = 460
        label.maximumNumberOfLines = 4

        let stack = NSStackView(views: [icon, label])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            stack.topAnchor.constraint(equalTo: effect.topAnchor),
            stack.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
            label.widthAnchor.constraint(lessThanOrEqualToConstant: 460),
        ])
        effect.frame.size = effect.fittingSize
        return effect
    }
}
