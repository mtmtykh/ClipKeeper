import SwiftUI
import ClipKeeperCore

struct DetailView: View {
    let item: ClipItem?
    let imageURL: URL?
    var ocrText: String?
    var urlMeta: ClipStore.URLMeta?
    var rawText: String?
    var cites: [BibTeX.CiteCandidate] = []
    /// キーの割り当て（案内の文に出す）。
    var keys = KeyBindings.defaults
    private static let textLimit = 20_000

    var body: some View {
        if let item {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        content(item)
                        academicHints
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(12)
                }
                Divider()
                meta(item)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            Color.clear
        }
    }

    @ViewBuilder private var academicHints: some View {
        if !cites.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("合う文献（\(keys[.pasteCite]?.displayString ?? "") で \\cite を貼る）").font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(cites, id: \.key) { c in
                    Text("\(c.key) — \(c.author) \(c.year) \(c.title)").font(.caption).lineLimit(2)
                }
            }
        }
        if let rawText {
            VStack(alignment: .leading, spacing: 4) {
                Text("変換前の文（\(keys[.pasteRaw]?.displayString ?? "") で貼る）").font(.caption.bold()).foregroundStyle(.secondary)
                Text(rawText.prefix(2000)).font(.system(size: 11)).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }

    @ViewBuilder private func content(_ item: ClipItem) -> some View {
        switch item.kind {
        case .image:
            VStack(alignment: .leading, spacing: 8) {
                if let url = imageURL, let image = NSImage(contentsOf: url) {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                }
                if let ocrText, !ocrText.isEmpty {
                    Text("読み取った文字").font(.caption.bold()).foregroundStyle(.secondary)
                    Text(ocrText).font(.system(size: 12)).textSelection(.enabled)
                }
            }
        case .color:
            VStack(alignment: .leading) {
                ColorSwatch(text: item.text).frame(height: 80)
                Text(item.text).font(.title3.monospaced()).textSelection(.enabled)
            }
        case .url:
            VStack(alignment: .leading, spacing: 8) {
                if let title = urlMeta?.title, !title.isEmpty {
                    HStack {
                        if let data = urlMeta?.icon, let icon = NSImage(data: data) {
                            Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                        }
                        Text(title).font(.headline)
                    }
                }
                if let summary = urlMeta?.summary, !summary.isEmpty {
                    Text(summary).font(.callout).foregroundStyle(.secondary)
                }
                Text(item.text).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                Text("⌘R でブラウザで開く").font(.caption).foregroundStyle(.tertiary)
            }
        default:
            let text = item.text.count > Self.textLimit ? String(item.text.prefix(Self.textLimit)) + "\n…" : item.text
            Text(text).font(.system(size: 12, design: item.kind == .text ? .default : .monospaced))
                .textSelection(.enabled)
        }
    }

    private func meta(_ item: ClipItem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                if let icon = IconCache.appIcon(bundleID: item.sourceBundleID) {
                    Image(nsImage: icon).resizable().frame(width: 14, height: 14)
                }
                Text(item.sourceName ?? String(localized: "不明なアプリ"))
                Spacer()
                Text(item.kind.title)
            }
            Text(item.updatedAt.formatted(date: .abbreviated, time: .standard))
            switch item.kind {
            case .image:
                Text("\(item.imageWidth ?? 0)×\(item.imageHeight ?? 0) px・\(ByteCountFormatter.string(fromByteCount: item.fileSize ?? 0, countStyle: .file))")
            case .file:
                if let size = item.fileSize { Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) }
            default:
                Text("\(item.charCount) 文字")
            }
        }
    }
}
