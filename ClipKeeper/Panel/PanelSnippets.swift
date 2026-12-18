import SwiftUI
import ClipKeeperCore

// MARK: - 履歴とスニペットの切り替え

struct TabBar: View {
    @ObservedObject var model: PanelViewModel
    @ObservedObject var settings: SettingsStore

    var body: some View {
        HStack(spacing: 8) {
            Picker("", selection: $model.tab) {
                Label("履歴", systemImage: "clock").tag(PanelTab.history)
                Label("スニペット", systemImage: "text.badge.star").tag(PanelTab.snippets)
                Label("最近のファイル", systemImage: "folder").tag(PanelTab.files)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
            Spacer()
            if let key = settings.settings.keyBindings[.nextTab] {
                Text("\(key.displayString) で切り替え").font(.caption2).foregroundStyle(.tertiary)
            }
        }
    }
}

struct FolderBar: View {
    @ObservedObject var model: PanelViewModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                chip(nil, name: String(localized: "すべて"))
                ForEach(model.folders) { f in chip(f.id, name: f.name) }
            }
        }
    }

    private func chip(_ id: Int64?, name: String) -> some View {
        Button { model.folderID = id } label: {
            Text(name).font(.caption)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(model.folderID == id ? Color.primary.opacity(0.12) : .clear))
                .foregroundStyle(model.folderID == id ? .primary : .secondary)
        }
        .buttonStyle(.plain)
    }
}

struct SnippetList: View {
    @ObservedObject var model: PanelViewModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(model.snippets.enumerated()), id: \.element.id) { index, s in
                        SnippetRow(snippet: s, number: index < 9 ? index + 1 : nil, numberPrefix: model.numberPrefix,
                                   selected: s.id == model.selectedSnippetID, model: model)
                            .id(s.id)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { model.onPasteSnippet?(s, false) }
                            .onTapGesture { model.selectedSnippetID = s.id }
                    }
                }
                .padding(6)
            }
            .overlay {
                if model.snippets.isEmpty {
                    VStack(spacing: 6) {
                        Text(model.query.isEmpty ? "スニペットはまだありません" : "見つかりませんでした").foregroundStyle(.secondary)
                        Text("履歴で ⌘S を押すか、設定の「スニペット」で登録できます").font(.caption).foregroundStyle(.tertiary)
                    }
                }
            }
            .onChange(of: model.selectedSnippetID) { _, id in if let id { proxy.scrollTo(id) } }
        }
    }
}

struct SnippetRow: View {
    let snippet: Snippet
    let number: Int?
    /// 番号の前に付ける修飾キー（⌘ など）。
    var numberPrefix = ""
    let selected: Bool
    let model: PanelViewModel

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: snippet.kind == .image ? "photo" : (Template.isTemplate(snippet.text) ? "curlybraces" : "text.alignleft"))
                .foregroundStyle(selected ? .white : .secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(snippet.displayTitle.isEmpty ? String(localized: "（題名なし）") : snippet.displayTitle)
                    .lineLimit(1).bold()
                if snippet.kind == .text {
                    Text(snippet.text.replacingOccurrences(of: "\n", with: " ⏎ "))
                        .lineLimit(model.expanded ? 8 : 1)
                        .font(.caption)
                        .foregroundStyle(selected ? .white.opacity(0.85) : .secondary)
                } else if let url = model.snippetImageURL(snippet), let image = NSImage(contentsOf: url) {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxHeight: 40)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let number {
                Text(numberPrefix + "\(number)").font(.caption2.monospacedDigit().bold())
                    .foregroundStyle(selected ? .white : .secondary)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Color.accentColor : .clear))
        .foregroundStyle(selected ? .white : .primary)
    }
}

struct SnippetDetail: View {
    let snippet: Snippet?
    let imageURL: URL?

    var body: some View {
        if let snippet {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    Group {
                        if snippet.kind == .image, let url = imageURL, let image = NSImage(contentsOf: url) {
                            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                        } else {
                            Text(snippet.text).font(.system(size: 12)).textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(12)
                }
                Divider()
                VStack(alignment: .leading, spacing: 3) {
                    Text(snippet.displayTitle).bold()
                    if snippet.kind == .text {
                        let fields = Template.fields(in: snippet.text)
                        if Template.isTemplate(snippet.text) {
                            Text(fields.isEmpty ? String(localized: "テンプレート（入力欄なし）")
                                 : String(localized: "テンプレート：\(fields.map(\.name).joined(separator: "、"))"))
                        }
                    }
                    Text("更新 \(snippet.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                }
                .font(.caption).foregroundStyle(.secondary)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            Color.clear
        }
    }
}
