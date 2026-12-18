import SwiftUI
import ClipKeeperCore

struct ClipRow: View {
    let item: ClipSummary
    let number: Int?
    /// 番号の前に付ける修飾キー（⌘ など）。
    var numberPrefix = ""
    let selected: Bool
    var inMulti = false
    var multiOrder: Int?
    var expanded = false
    var urlMeta: ClipStore.URLMeta?
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: item.kind.symbolName)
                .foregroundStyle(selected ? .white : .secondary)
                .frame(width: 16)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                Text(item.updatedAt.elapsedText)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(selected ? .white.opacity(0.85) : .secondary)
                HStack(spacing: 4) {
                    if let icon = IconCache.appIcon(bundleID: item.sourceBundleID) {
                        Image(nsImage: icon).resizable().frame(width: 14, height: 14)
                    }
                    if let number {
                        Text(numberPrefix + "\(number)")
                            .font(.caption2.monospacedDigit().bold())
                            .foregroundStyle(selected ? .white : .secondary)
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(rowFill))
        .overlay(alignment: .topLeading) {
            if let multiOrder {
                Text("\(multiOrder)")
                    .font(.system(size: 9, weight: .bold).monospacedDigit()).foregroundStyle(.white)
                    .frame(minWidth: 15, minHeight: 15)
                    .background(Circle().fill(Color.accentColor))
                    .overlay(Circle().stroke(.background, lineWidth: 1.5))
                    .offset(x: -4, y: -4)
            }
        }
        .foregroundStyle(selected ? .white : .primary)
        // マウスを重ねたらすぐ薄く色を付ける（動きは付けない）
        .onHover { hovering = $0 }
    }

    private var rowFill: Color {
        if selected { return .accentColor }
        if inMulti { return Color.accentColor.opacity(0.22) }
        return hovering ? Color.primary.opacity(0.06) : .clear
    }

    @ViewBuilder private var content: some View {
        switch item.kind {
        case .image:
            HStack(spacing: 6) {
                if let image = IconCache.thumbnail(id: item.id, data: item.thumbnail) {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxHeight: expanded ? 120 : 40)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }
                if let w = item.imageWidth, let h = item.imageHeight {
                    Text("\(w)×\(h)").font(.caption).foregroundStyle(selected ? .white.opacity(0.85) : .secondary)
                }
            }
        case .color:
            HStack(spacing: 6) {
                ColorSwatch(text: item.preview).frame(width: 16, height: 16)
                Text(item.preview).lineLimit(1)
            }
        case .file:
            Text(item.preview.split(separator: "\n").map { ($0 as NSString).lastPathComponent }.joined(separator: ", "))
                .lineLimit(expanded ? 6 : 1)
        case .url:
            HStack(spacing: 6) {
                if let data = urlMeta?.icon, let icon = NSImage(data: data) {
                    Image(nsImage: icon).resizable().frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 3))
                }
                VStack(alignment: .leading, spacing: 1) {
                    if let title = urlMeta?.title, !title.isEmpty {
                        Text(title).lineLimit(1)
                        Text(item.preview).font(.caption).lineLimit(1)
                            .foregroundStyle(selected ? .white.opacity(0.8) : .secondary)
                    } else {
                        Text(item.preview).lineLimit(expanded ? 4 : 1)
                    }
                }
            }
        default:
            if expanded {
                Text(item.preview.trimmingCharacters(in: .whitespacesAndNewlines))
                    .lineLimit(12)
                    .font(.system(size: 12))
            } else {
                Text(item.preview.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ⏎ "))
                    .lineLimit(2)
            }
        }
    }
}

struct ColorSwatch: View {
    let text: String
    var body: some View {
        let c = ColorParser.parse(text)
        RoundedRectangle(cornerRadius: 3)
            .fill(Color(.sRGB, red: c?.r ?? 0, green: c?.g ?? 0, blue: c?.b ?? 0, opacity: c?.a ?? 0))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(.secondary.opacity(0.5), lineWidth: 0.5))
    }
}

extension ClipKind {
    var symbolName: String {
        switch self {
        case .text: return "text.alignleft"
        case .image: return "photo"
        case .url: return "link"
        case .file: return "doc"
        case .color: return "paintpalette"
        }
    }

    var title: String {
        switch self {
        case .text: return String(localized: "テキスト")
        case .image: return String(localized: "画像")
        case .url: return String(localized: "URL")
        case .file: return String(localized: "ファイル")
        case .color: return String(localized: "色")
        }
    }
}

extension Date {
    /// 「3分前」のような経過時間。
    var elapsedText: String {
        let s = max(0, Int(Date().timeIntervalSince(self)))
        if s < 60 { return String(localized: "今") }
        if s < 3600 { return String(localized: "\(s / 60)分前") }
        if s < 86_400 { return String(localized: "\(s / 3600)時間前") }
        if s < 86_400 * 30 { return String(localized: "\(s / 86_400)日前") }
        return formatted(date: .numeric, time: .omitted)
    }
}
