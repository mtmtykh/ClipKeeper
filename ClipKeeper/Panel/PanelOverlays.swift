import SwiftUI
import ClipKeeperCore

// MARK: - 重ねて出す入力欄

struct SaveSnippetOverlay: View {
    @ObservedObject var model: PanelViewModel
    @State var draft: SaveSnippetDraft
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("スニペットに登録").font(.headline)
            Picker("フォルダ", selection: $draft.folderID) {
                ForEach(model.folders) { f in Text(f.name).tag(Optional(f.id!)) }
            }
            TextField("題名", text: $draft.title)
                .textFieldStyle(.roundedBorder)
                .focused($titleFocused)
                .onSubmit { model.commitSaveSnippet(draft) }
            HStack {
                Text("Enter で登録、Esc でやめる").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("やめる") { model.overlay = nil }
                Button("登録") { model.commitSaveSnippet(draft) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 360)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.thickMaterial).shadow(color: .black.opacity(0.22), radius: 18, y: 8))
        .onAppear { DispatchQueue.main.async { titleFocused = true } }
    }
}

struct TemplateOverlay: View {
    @ObservedObject var model: PanelViewModel
    @State var draft: TemplateDraft
    @FocusState private var focused: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(draft.snippet.displayTitle).font(.headline)
            ForEach(draft.fields.indices, id: \.self) { i in
                LabeledContent(draft.fields[i].name) {
                    TextField(draft.fields[i].defaultValue ?? "", text: $draft.values[i])
                        .textFieldStyle(.roundedBorder)
                        .focused($focused, equals: i)
                        .onSubmit { model.onCommitTemplate?(draft) }
                }
            }
            HStack {
                Text("Tab で次の欄、Enter で貼り付け、Esc でやめる").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("やめる") { model.overlay = nil }
                Button("貼り付け") { model.onCommitTemplate?(draft) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 420)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.thickMaterial).shadow(color: .black.opacity(0.22), radius: 18, y: 8))
        .onAppear { DispatchQueue.main.async { focused = 0 } }
    }
}
