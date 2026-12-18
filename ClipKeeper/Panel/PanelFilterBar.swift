import SwiftUI
import ClipKeeperCore

struct FilterBar: View {
    @ObservedObject var model: PanelViewModel
    @ObservedObject var settings: SettingsStore
    @State private var showCharRange = false

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                Button("すべて") { model.kindFilter = nil }
                Divider()
                ForEach(ClipKind.allCases, id: \.self) { kind in
                    Button { model.kindFilter = kind } label: { Label(kind.title, systemImage: kind.symbolName) }
                }
            } label: {
                Label(model.kindFilter?.title ?? String(localized: "種類"), systemImage: model.kindFilter?.symbolName ?? "square.grid.2x2")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(Text("\(settings.settings.keyBindings[.filterKind]?.displayString ?? "") のあとに種類のキー"))

            Button {
                showCharRange.toggle()
            } label: {
                Label(charLabel, systemImage: "textformat.size")
            }
            .buttonStyle(.borderless)
            .popover(isPresented: $showCharRange, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("文字数").font(.headline)
                    RangeSlider(range: $model.charRange, labels: PanelViewModel.charTickLabels)
                        .frame(width: 260)
                }
                .padding(14)
            }

            Menu {
                Button("すべてのアプリ") { model.appFilter = nil }
                Divider()
                ForEach(model.sourceApps, id: \.bundleID) { app in
                    Button {
                        model.appFilter = app.bundleID
                    } label: {
                        if let icon = IconCache.appIcon(bundleID: app.bundleID) {
                            Image(nsImage: icon)
                        }
                        Text("\(app.name)（\(app.count)）")
                    }
                }
            } label: {
                Label(appLabel, systemImage: "app")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            if model.hasNarrowing {
                Button("解除") { model.clearNarrowing() }
                    .buttonStyle(.borderless)
                    .font(.caption)
            }
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var charLabel: String {
        let r = model.charRange
        if r == 0...4 { return String(localized: "文字数") }
        return "\(PanelViewModel.charTickLabels[r.lowerBound])〜\(PanelViewModel.charTickLabels[r.upperBound])"
    }

    private var appLabel: String {
        guard let id = model.appFilter else { return String(localized: "アプリ") }
        return model.sourceApps.first { $0.bundleID == id }?.name ?? id
    }
}

/// つまみが2つあるスライダー（目盛りの位置で止まる）。
struct RangeSlider: View {
    @Binding var range: ClosedRange<Int>
    let labels: [String]

    var body: some View {
        let steps = labels.count - 1
        VStack(spacing: 4) {
            GeometryReader { geo in
                let width = geo.size.width - 16
                let x = { (i: Int) in 8 + width * CGFloat(i) / CGFloat(steps) }
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary).frame(height: 4).padding(.horizontal, 8)
                    Capsule().fill(Color.accentColor)
                        .frame(width: x(range.upperBound) - x(range.lowerBound), height: 4)
                        .offset(x: x(range.lowerBound))
                    knob.position(x: x(range.lowerBound), y: 10)
                        .gesture(DragGesture().onChanged { v in
                            let i = index(at: v.location.x, width: width, steps: steps)
                            range = min(i, range.upperBound)...range.upperBound
                        })
                    knob.position(x: x(range.upperBound), y: 10)
                        .gesture(DragGesture().onChanged { v in
                            let i = index(at: v.location.x, width: width, steps: steps)
                            range = range.lowerBound...max(i, range.lowerBound)
                        })
                }
            }
            .frame(height: 20)
            HStack {
                ForEach(labels.indices, id: \.self) { i in
                    Text(labels[i]).font(.caption2).foregroundStyle(.secondary)
                    if i < labels.count - 1 { Spacer() }
                }
            }
        }
    }

    private var knob: some View {
        Circle().fill(.white).shadow(radius: 1).frame(width: 16, height: 16)
    }

    private func index(at x: CGFloat, width: CGFloat, steps: Int) -> Int {
        min(max(Int(((x - 8) / width * CGFloat(steps)).rounded()), 0), steps)
    }
}

/// ⌘T のあとに出す種類の一覧。
struct KindPickerOverlay: View {
    let keys: KindFilterKeys
    let current: ClipKind?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("種類で絞り込む").font(.headline)
            ForEach(keys.entries, id: \.keyCode) { entry in
                HStack {
                    Text(KeyCodes.name(for: entry.keyCode))
                        .font(.system(.body, design: .monospaced).bold())
                        .frame(width: 28)
                    if let kind = entry.kind {
                        Label(kind.title, systemImage: kind.symbolName)
                    } else {
                        Label("すべて", systemImage: "square.grid.2x2")
                    }
                    if entry.kind == current { Image(systemName: "checkmark").foregroundStyle(.secondary) }
                }
            }
            Text("Esc でやめる").font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.thickMaterial).shadow(color: .black.opacity(0.22), radius: 18, y: 8))
    }
}
