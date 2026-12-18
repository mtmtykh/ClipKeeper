import SwiftUI
import UniformTypeIdentifiers
import ClipKeeperCore

struct ImageEditorPane: View {
    let original: Data
    let actions: EditorActions
    @State private var base: CGImage?        // 切り抜きを当てたあとの画像
    @State private var selection: CGRect?    // 画像の画素の座標での切り抜きの範囲
    @State private var scale = 1.0
    @State private var widthText = ""
    @State private var heightText = ""
    @State private var lockAspect = true
    @State private var format: ImageFormat
    @State private var quality: Double
    @State private var outputData: Data?
    @State private var encodeWork: DispatchWorkItem?
    // 書き込み
    @State private var mode = Mode.crop
    @State private var doc = AnnotationDocument()
    @State private var tool = Annotation.Tool.arrow
    @State private var penColor = Color.red
    @State private var lineWidth = 4.0
    @State private var composed: CGImage?     // 書き込みを焼き込んだ画像
    @State private var pendingTextPoint: CGPoint?
    @State private var pendingText = ""

    enum Mode: Hashable { case crop, annotate }

    init(original: Data, settings: EditorSettings, actions: EditorActions) {
        self.original = original
        self.actions = actions
        _format = State(initialValue: settings.imageFormat.isWritable ? settings.imageFormat : .png)
        _quality = State(initialValue: settings.imageQuality)
        _base = State(initialValue: ImageEditing.load(original))
    }

    private var targetSize: (w: Int, h: Int) {
        guard let base else { return (0, 0) }
        if let w = Int(widthText), let h = Int(heightText), w > 0, h > 0 { return (w, h) }
        return (max(1, Int(Double(base.width) * scale)), max(1, Int(Double(base.height) * scale)))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 6) {
                    Picker("", selection: $mode) {
                        Text("切り抜き").tag(Mode.crop)
                        Text("書き込み").tag(Mode.annotate)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 220)
                    if mode == .crop {
                        CropCanvas(image: composed ?? base, selection: $selection)
                    } else {
                        AnnotateCanvas(image: composed ?? base, tool: tool, color: currentRGBA, lineWidth: lineWidth) { a in
                            if a.tool == .text { pendingTextPoint = a.start; pendingText = "" } else { doc.add(a) }
                        }
                    }
                }
                .frame(minWidth: 360, minHeight: 300)
                Form {
                    if mode == .annotate { annotateSection }
                    if mode == .crop {
                    Section("切り抜き") {
                        Text(selection == nil ? "画像の上をドラッグして範囲を選びます" : "\(Int(selection!.width))×\(Int(selection!.height)) px")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Button("切り抜く") { applyCrop() }.disabled(selection == nil)
                            Button("元に戻す") { base = ImageEditing.load(original); selection = nil; doc = AnnotationDocument(); resetSize() }
                        }
                    }
                    }
                    Section("大きさ") {
                        HStack {
                            Slider(value: $scale, in: 0.05...1, step: 0.05) { Text("比率") }
                                .onChange(of: scale) { syncFieldsFromScale() }
                            Text("\(Int(scale * 100))%").monospacedDigit().frame(width: 44)
                        }
                        HStack {
                            TextField("幅", text: $widthText).frame(width: 70)
                                .onSubmit { fieldsChanged(width: true) }
                            Text("×")
                            TextField("高さ", text: $heightText).frame(width: 70)
                                .onSubmit { fieldsChanged(width: false) }
                            Text("px")
                        }
                        Toggle("縦横の比を固定する", isOn: $lockAspect)
                    }
                    Section("形式と軽量化") {
                        Picker("形式", selection: $format) {
                            ForEach(ImageFormat.allCases, id: \.self) { f in
                                Text(f.isWritable ? f.rawValue.uppercased() : "\(f.rawValue.uppercased())（この Mac では書き出せません）")
                                    .tag(f)
                                    .selectionDisabled(!f.isWritable)
                            }
                        }
                        if format.supportsQuality {
                            HStack {
                                Slider(value: $quality, in: 0.05...1) { Text("品質") }
                                Text("\(Int(quality * 100))").monospacedDigit().frame(width: 30)
                            }
                        }
                        LabeledContent("変換前", value: ByteCountFormatter.string(fromByteCount: Int64(original.count), countStyle: .file))
                        LabeledContent("変換後", value: outputData.map { ByteCountFormatter.string(fromByteCount: Int64($0.count), countStyle: .file) } ?? "…")
                        LabeledContent("大きさ", value: "\(targetSize.w)×\(targetSize.h) px")
                    }
                }
                .formStyle(.grouped)
                .frame(width: 300)
            }
            .padding(10)
            EditorButtons(actions: actions, output: { outputData.map { .image($0, format.utType.identifier) } },
                          extra: AnyView(Button("ファイルに保存…", action: saveToFile).disabled(outputData == nil)))
        }
        .frame(minWidth: 720, minHeight: 520)
        .onAppear { resetSize(); scheduleEncode() }
        .onChange(of: format) { scheduleEncode() }
        .onChange(of: quality) { scheduleEncode() }
        .onChange(of: widthText) { scheduleEncode() }
        .onChange(of: heightText) { scheduleEncode() }
        .onChange(of: base) { recompose() }
        .onChange(of: doc) { recompose() }
        .sheet(isPresented: Binding(get: { pendingTextPoint != nil }, set: { if !$0 { pendingTextPoint = nil } })) {
            VStack(alignment: .leading, spacing: 10) {
                Text("入れる文字").font(.headline)
                TextField("文字", text: $pendingText).frame(width: 280).onSubmit(commitText)
                HStack {
                    Spacer()
                    Button("やめる") { pendingTextPoint = nil }.keyboardShortcut(.cancelAction)
                    Button("入れる", action: commitText).keyboardShortcut(.defaultAction)
                }
            }
            .padding(16)
        }
    }

    private var currentRGBA: Annotation.RGBA {
        let c = NSColor(penColor).usingColorSpace(.sRGB) ?? .red
        return Annotation.RGBA(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent))
    }

    @ViewBuilder private var annotateSection: some View {
        Section("書き込み") {
            Picker("道具", selection: $tool) {
                Label("矢印", systemImage: "arrow.up.right").tag(Annotation.Tool.arrow)
                Label("四角", systemImage: "rectangle").tag(Annotation.Tool.rectangle)
                Label("文字", systemImage: "textformat").tag(Annotation.Tool.text)
                Label("ハイライト", systemImage: "highlighter").tag(Annotation.Tool.highlight)
                Label("モザイク", systemImage: "square.grid.3x3").tag(Annotation.Tool.mosaic)
            }
            ColorPicker("色", selection: $penColor, supportsOpacity: false)
            HStack {
                Slider(value: $lineWidth, in: 1...20, step: 1) { Text("太さ") }
                Text("\(Int(lineWidth))").monospacedDigit().frame(width: 24)
            }
            HStack {
                Button { doc.undo() } label: { Label("元に戻す", systemImage: "arrow.uturn.backward") }
                    .keyboardShortcut("z", modifiers: .command).disabled(!doc.canUndo)
                Button { doc.redo() } label: { Label("やり直す", systemImage: "arrow.uturn.forward") }
                    .keyboardShortcut("z", modifiers: [.command, .shift]).disabled(!doc.canRedo)
            }
            Button("書き込みをすべて消す") { doc.removeAll() }.disabled(doc.items.isEmpty)
            Text("文字を入れたい場所を押してから打ちます。").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func commitText() {
        if let p = pendingTextPoint, !pendingText.isEmpty {
            doc.add(Annotation(tool: .text, start: p, end: p, color: currentRGBA, lineWidth: lineWidth, text: pendingText))
        }
        pendingTextPoint = nil
    }

    /// 書き込みを焼き込み直し、変換し直す。
    private func recompose() {
        if let base, !doc.items.isEmpty {
            composed = AnnotationRenderer.render(base, annotations: doc.items)
        } else {
            composed = nil
        }
        scheduleEncode()
    }

    private func resetSize() {
        scale = 1
        syncFieldsFromScale()
    }

    private func syncFieldsFromScale() {
        guard let base else { return }
        widthText = "\(max(1, Int(Double(base.width) * scale)))"
        heightText = "\(max(1, Int(Double(base.height) * scale)))"
    }

    private func fieldsChanged(width: Bool) {
        guard let base, lockAspect else { return }
        if width, let w = Int(widthText) {
            heightText = "\(ImageEditing.fittedSize(original: (base.width, base.height), width: w, height: nil).h)"
        } else if !width, let h = Int(heightText) {
            widthText = "\(ImageEditing.fittedSize(original: (base.width, base.height), width: nil, height: h).w)"
        }
    }

    private func applyCrop() {
        guard let source = composed ?? base, let selection, let cropped = ImageEditing.crop(source, to: selection) else { return }
        // 書き込みは切り抜いた画像に焼き込んだので、一覧は空にする。
        doc = AnnotationDocument()
        self.base = cropped
        self.selection = nil
        resetSize()
    }

    /// 変換は重いので、少し待ってから裏で行う。
    private func scheduleEncode() {
        encodeWork?.cancel()
        guard let base = composed ?? base else { return }
        let size = targetSize
        let format = self.format
        let quality = self.quality
        let work = DispatchWorkItem {
            let image = (size.w == base.width && size.h == base.height) ? base : ImageEditing.resize(base, width: size.w, height: size.h)
            let data = image.flatMap { ImageEditing.encode($0, format: format, quality: quality) }
            DispatchQueue.main.async { outputData = data }
        }
        encodeWork = work
        outputData = nil
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private func saveToFile() {
        guard let outputData else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.utType]
        panel.nameFieldStringValue = "image.\(format.fileExtension)"
        // 編集画面は手前に浮かぶパネルなので、保存の画面はその窓に付けて出す（後ろに隠れないように）
        let write: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            try? outputData.write(to: url, options: .atomic)
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: write)
        } else {
            write(panel.runModal())
        }
    }
}

/// 画像を表示し、ドラッグで切り抜きの範囲を選ぶ。
struct CropCanvas: View {
    let image: CGImage?
    @Binding var selection: CGRect?
    @State private var dragStart: CGPoint?

    var body: some View {
        GeometryReader { geo in
            if let image {
                let fit = fitRect(image: image, in: geo.size)
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.05)
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .frame(width: fit.width, height: fit.height)
                        .offset(x: fit.minX, y: fit.minY)
                    if let sel = selection {
                        let k = fit.width / CGFloat(image.width)
                        Rectangle()
                            .stroke(Color.accentColor, lineWidth: 2)
                            .background(Color.accentColor.opacity(0.15))
                            .frame(width: sel.width * k, height: sel.height * k)
                            .offset(x: fit.minX + sel.minX * k, y: fit.minY + sel.minY * k)
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 2)
                    .onChanged { v in
                        let k = CGFloat(image.width) / fit.width
                        func px(_ p: CGPoint) -> CGPoint {
                            CGPoint(x: min(max((p.x - fit.minX) * k, 0), CGFloat(image.width)),
                                    y: min(max((p.y - fit.minY) * k, 0), CGFloat(image.height)))
                        }
                        let a = px(v.startLocation), b = px(v.location)
                        selection = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
                    })
            } else {
                Text("画像を読めませんでした").foregroundStyle(.secondary)
            }
        }
    }

    private func fitRect(image: CGImage, in size: CGSize) -> CGRect {
        let iw = CGFloat(image.width), ih = CGFloat(image.height)
        let k = min(size.width / iw, size.height / ih, 1)
        let w = iw * k, h = ih * k
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }
}

/// ドラッグで書き込みを足す。描いている途中は SwiftUI の図形で見せる。
struct AnnotateCanvas: View {
    let image: CGImage?
    let tool: Annotation.Tool
    let color: Annotation.RGBA
    let lineWidth: Double
    let onAdd: (Annotation) -> Void
    @State private var draft: (CGPoint, CGPoint)?

    var body: some View {
        GeometryReader { geo in
            if let image {
                let fit = fitRect(image: image, in: geo.size)
                let k = fit.width / CGFloat(image.width)
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.05)
                    Image(decorative: image, scale: 1).resizable()
                        .frame(width: fit.width, height: fit.height)
                        .offset(x: fit.minX, y: fit.minY)
                    if let (a, b) = draft {
                        let p1 = CGPoint(x: fit.minX + a.x * k, y: fit.minY + a.y * k)
                        let p2 = CGPoint(x: fit.minX + b.x * k, y: fit.minY + b.y * k)
                        let c = Color(.sRGB, red: color.r, green: color.g, blue: color.b)
                        if tool == .arrow {
                            Path { p in p.move(to: p1); p.addLine(to: p2) }.stroke(c, lineWidth: max(1, lineWidth * k))
                        } else {
                            Rectangle()
                                .stroke(tool == .mosaic ? Color.gray : c, style: StrokeStyle(lineWidth: max(1, lineWidth * k), dash: tool == .mosaic ? [4] : []))
                                .background(tool == .highlight ? c.opacity(0.35) : .clear)
                                .frame(width: abs(p2.x - p1.x), height: abs(p2.y - p1.y))
                                .offset(x: min(p1.x, p2.x), y: min(p1.y, p2.y))
                        }
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        guard tool != .text else { return }
                        draft = (px(v.startLocation, fit, image), px(v.location, fit, image))
                    }
                    .onEnded { v in
                        let a = px(v.startLocation, fit, image), b = px(v.location, fit, image)
                        draft = nil
                        if tool == .text {
                            onAdd(Annotation(tool: .text, start: b, end: b, color: color, lineWidth: lineWidth))
                        } else if hypot(a.x - b.x, a.y - b.y) > 3 {
                            onAdd(Annotation(tool: tool, start: a, end: b, color: color, lineWidth: lineWidth))
                        }
                    })
            }
        }
    }

    private func px(_ p: CGPoint, _ fit: CGRect, _ image: CGImage) -> CGPoint {
        let k = CGFloat(image.width) / fit.width
        return CGPoint(x: min(max((p.x - fit.minX) * k, 0), CGFloat(image.width)),
                       y: min(max((p.y - fit.minY) * k, 0), CGFloat(image.height)))
    }

    private func fitRect(image: CGImage, in size: CGSize) -> CGRect {
        let iw = CGFloat(image.width), ih = CGFloat(image.height)
        let k = min(size.width / iw, size.height / ih, 1)
        return CGRect(x: (size.width - iw * k) / 2, y: (size.height - ih * k) / 2, width: iw * k, height: ih * k)
    }
}
