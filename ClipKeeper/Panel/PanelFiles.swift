import SwiftUI
import ClipKeeperCore

// MARK: - 最近のファイル

struct FileList: View {
    @ObservedObject var model: PanelViewModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(model.visibleFiles.enumerated()), id: \.element.id) { index, entry in
                        FileRow(entry: entry, number: index < 9 ? index + 1 : nil, numberPrefix: model.numberPrefix, selected: entry.id == model.selectedFileID)
                            .id(entry.id)
                            .contentShape(Rectangle())
                            .onDrag { NSItemProvider(contentsOf: entry.url) ?? NSItemProvider() }
                            .onTapGesture(count: 2) { model.onPasteFile?(entry.url) }
                            .onTapGesture { model.selectedFileID = entry.id }
                    }
                }
                .padding(6)
            }
            .overlay {
                if model.visibleFiles.isEmpty {
                    Text("ファイルはありません（設定の「最近のファイル」でフォルダを選べます）")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
                }
            }
            .onChange(of: model.selectedFileID) { _, id in if let id { proxy.scrollTo(id) } }
        }
    }
}

struct FileRow: View {
    let entry: RecentFiles.Entry
    let number: Int?
    /// 番号の前に付ける修飾キー（⌘ など）。
    var numberPrefix = ""
    let selected: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: entry.url.path))
                .resizable().frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.url.lastPathComponent).lineLimit(1)
                Text(entry.url.deletingLastPathComponent().lastPathComponent)
                    .font(.caption).foregroundStyle(selected ? .white.opacity(0.8) : .secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                Text(entry.date.elapsedText).font(.caption2)
                    .foregroundStyle(selected ? .white.opacity(0.85) : .secondary)
                if let number {
                    Text(numberPrefix + "\(number)").font(.caption2.monospacedDigit().bold())
                        .foregroundStyle(selected ? .white : .secondary)
                }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Color.accentColor : .clear))
        .foregroundStyle(selected ? .white : .primary)
    }
}

struct FileDetail: View {
    let entry: RecentFiles.Entry?

    var body: some View {
        if let entry {
            VStack(alignment: .leading, spacing: 8) {
                if let image = NSImage(contentsOf: entry.url), !entry.isDirectory {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxHeight: 260)
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: entry.url.path)).resizable().frame(width: 96, height: 96)
                }
                Text(entry.url.lastPathComponent).font(.headline).textSelection(.enabled)
                Text(entry.url.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                Text(entry.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                if let size = entry.size {
                    Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)).font(.caption).foregroundStyle(.secondary)
                }
                Text("Enter でファイルとして貼り付け、ドラッグでほかのアプリへ").font(.caption).foregroundStyle(.tertiary)
                Spacer()
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Color.clear
        }
    }
}


/// 入力監視の許可がないときに、パネルの上に出す細い帯。操作は止めない。
