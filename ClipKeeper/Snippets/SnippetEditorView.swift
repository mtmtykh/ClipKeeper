import AppKit
import SwiftUI
import ClipKeeperCore

/// スニペットの編集画面。上に道具の並び、左にフォルダと項目、右に選んだものの編集欄。
struct SnippetEditorView: View {
    @ObservedObject var model: SnippetEditorModel

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            HSplitView {
                sidebar
                    .frame(minWidth: 220, idealWidth: 270, maxWidth: 420)
                detail
                    .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 680, minHeight: 420)
    }

    // MARK: - 道具の並び

    private var toolbar: some View {
        HStack(spacing: 4) {
            ToolButton(symbol: "doc.badge.plus", title: "スニペット追加") { model.addSnippet() }
            ToolButton(symbol: "folder.badge.plus", title: "フォルダ追加") { model.addFolder() }
            ToolButton(symbol: "photo.badge.plus", title: "画像を追加") { model.addImage() }
            ToolButton(symbol: "trash", title: "削除") { model.deleteSelected() }
                .disabled(!model.canDelete)
            Divider().frame(height: 32).padding(.horizontal, 6)
            ToolButton(symbol: "square.and.arrow.down", title: "読み込む") { model.importFile() }
            ToolButton(symbol: "square.and.arrow.up", title: "書き出す") { model.exportFile() }
            Spacer()
            if let message = model.message {
                Text(message).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    // MARK: - 左の一覧

    private var sidebar: some View {
        List(selection: $model.selection) {
            ForEach(model.rows) { row in
                rowView(row)
                    .tag(row.node)
                    .contextMenu {
                        Button("削除…", role: .destructive) {
                            model.selection = row.node
                            model.deleteSelected()
                        }
                    }
            }
            .onMove { model.move($0, to: $1) }
        }
        .listStyle(.sidebar)
        .onDeleteCommand { model.deleteSelected() }
    }

    @ViewBuilder private func rowView(_ row: SnippetOutline.Row) -> some View {
        switch row.node {
        case .folder(let id):
            HStack(spacing: 4) {
                Button { model.toggle(id) } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(model.expanded.contains(id) ? 90 : 0))
                        .frame(width: 14, height: 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                Image(systemName: "folder")
                Text(model.folder(id)?.name ?? "")
                Spacer()
                if let f = model.folder(id), let key = model.folderShortcut(f) {
                    Text(key.displayString).font(.caption).foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.4)))
                }
                Text("\(model.snippetsByFolder[id]?.count ?? 0)").foregroundStyle(.secondary).monospacedDigit()
            }
        case .snippet(let id):
            if let s = model.snippet(id) {
                HStack(spacing: 6) {
                    Image(systemName: s.kind == .image ? "photo" : (Template.isTemplate(s.text) ? "curlybraces" : "text.alignleft"))
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                    Text(s.displayTitle.isEmpty ? String(localized: "（題名なし）") : s.displayTitle)
                        .lineLimit(1)
                }
                .padding(.leading, 22)
            }
        }
    }

    // MARK: - 右の編集欄

    @ViewBuilder private var detail: some View {
        if let s = model.selectedSnippet {
            snippetDetail(s)
        } else if let f = model.selectedFolder, let id = f.id {
            folderDetail(id)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "text.badge.star").font(.system(size: 32)).foregroundStyle(.tertiary)
                Text("左でフォルダかスニペットを選んでください").foregroundStyle(.secondary)
                Text("ドラッグで並べ替えたり、ほかのフォルダへ移したりできます").font(.callout).foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func folderDetail(_ id: Int64) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("フォルダの名前").font(.headline)
            TextField("名前", text: $model.folderName)
                .textFieldStyle(.roundedBorder)
            Text("スニペット \(model.snippetsByFolder[id]?.count ?? 0) 件").foregroundStyle(.secondary)
            Button("このフォルダにスニペットを追加") { model.addSnippet() }
            if let folder = model.folder(id) {
                Divider().padding(.vertical, 4)
                Text("このフォルダを開くキー").font(.headline)
                HStack {
                    ShortcutRecorder(display: model.folderShortcut(folder)?.displayString, allowsModifierDoubleTap: true) { recorded in
                        model.setFolderShortcut(recorded, for: folder)
                    }
                    Button {
                        model.setFolderShortcut(nil, for: folder)
                    } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .help("割り当てを外す")
                        .disabled(model.folderShortcut(folder) == nil)
                }
                Text("どのアプリにいても、このキーでこのフォルダのスニペットがカーソルの位置に一覧で出ます。1〜9 の数字キーかクリックで選ぶと貼ります。⌥ を2回すばやく押すような、修飾キーだけの2回押しも決められます（入力監視の許可が要ります）。")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .padding(16)
    }

    private func snippetDetail(_ s: Snippet) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("題名", text: $model.draftTitle)
                    .textFieldStyle(.roundedBorder)
                    .font(.title3)
                Picker("", selection: Binding(get: { s.folderId ?? 0 }, set: { model.moveSelected(to: $0) })) {
                    ForEach(model.folders) { f in
                        Label(f.name, systemImage: "folder").tag(f.id ?? 0)
                    }
                }
                .labelsHidden()
                .frame(width: 160)
                .help("入れるフォルダ")
            }
            if s.kind == .text {
                templateBar
                TemplateTextView(text: $model.draftText, model: model)
                    .frame(minHeight: 160)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor)))
                templateSummary
            } else if let url = model.store.imageURL(for: s), let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(16)
    }

    /// 穴埋めの記法を、カーソルの位置に入れるボタン。
    private var templateBar: some View {
        HStack(spacing: 6) {
            Text("穴埋めを入れる").font(.callout).foregroundStyle(.secondary)
            Button { model.insertField() } label: { Label("入力欄", systemImage: "character.cursor.ibeam") }
                .help("貼る直前に入力する欄（{{名前}}）。{{名前:初期値}} と書くと初期値が入ります")
            Button { model.insertToken(String(localized: "日付")) } label: { Label("日付", systemImage: "calendar") }
                .help("今日の日付（{{日付}}）。{{日付:yyyy年M月d日}} のように形を決められます")
            Button { model.insertToken(String(localized: "時刻")) } label: { Label("時刻", systemImage: "clock") }
                .help("今の時刻（{{時刻}}）。{{時刻:HH:mm}} のように形を決められます")
            Button { model.insertToken(String(localized: "クリップボード")) } label: { Label("クリップボード", systemImage: "doc.on.clipboard") }
                .help("今のクリップボードの中身（{{クリップボード}}）")
        }
        .controlSize(.small)
    }

    /// 貼るときに聞く欄と、貼ったときの見え方。
    @ViewBuilder private var templateSummary: some View {
        let fields = Template.fields(in: model.draftText)
        if Template.isTemplate(model.draftText) {
            VStack(alignment: .leading, spacing: 6) {
                if fields.isEmpty {
                    Text("入力欄はありません。貼るとそのまま入ります").font(.callout).foregroundStyle(.secondary)
                } else {
                    let list = fields.map { f in
                        f.defaultValue.map { String(localized: "\(f.name)（初期値 \($0)）") } ?? f.name
                    }.joined(separator: String(localized: "、"))
                    Text(String(localized: "貼るときに聞く欄: \(list)")).font(.callout).foregroundStyle(.secondary)
                }
                Text("貼るとこうなります").font(.callout.bold()).foregroundStyle(.secondary)
                ScrollView {
                    Text(model.preview)
                        .font(.system(size: 12))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 110)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .controlBackgroundColor)))
            }
        } else {
            Text("{{宛名}} のように書くと、貼る直前に入力欄が出ます。上のボタンでも入れられます。")
                .font(.callout).foregroundStyle(.tertiary)
        }
    }
}

/// 道具の並びのボタン（しるしの下に名前）。
private struct ToolButton: View {
    let symbol: String
    let title: LocalizedStringKey
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 17)).frame(height: 20)
                Text(title).font(.caption2)
            }
            .frame(minWidth: 64)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(isEnabled ? Color.primary : Color.secondary.opacity(0.5))
    }
}

/// スニペットの本文の欄。カーソルの位置に穴埋めの記法を入れられるよう、NSTextView を使う。
struct TemplateTextView: NSViewRepresentable {
    @Binding var text: String
    let model: SnippetEditorModel

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        guard let textView = scroll.documentView as? NSTextView else { return scroll }
        textView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.textContainerInset = NSSize(width: 6, height: 6)
        textView.string = text
        textView.delegate = context.coordinator
        context.coordinator.textView = textView
        let coordinator = context.coordinator
        model.insertIntoText = { [weak coordinator] snippet, inner in coordinator?.insert(snippet, selectInner: inner) }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let textView = scroll.documentView as? NSTextView, textView.string != text else { return }
        textView.string = text
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        weak var textView: NSTextView?

        init(text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            text.wrappedValue = textView.string
        }

        /// カーソルの位置（選んでいればその範囲）に入れる。`selectInner` があれば、入れた文のその範囲を選ぶ。
        func insert(_ snippet: String, selectInner: Range<Int>?) {
            guard let textView else { return }
            let range = textView.selectedRange()
            textView.window?.makeFirstResponder(textView)
            textView.insertText(snippet, replacementRange: range)
            if let inner = selectInner {
                textView.setSelectedRange(NSRange(location: range.location + inner.lowerBound, length: inner.count))
            }
        }
    }
}
