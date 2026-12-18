import SwiftUI
import ClipKeeperCore

struct PanelView: View {
    @ObservedObject var model: PanelViewModel
    @ObservedObject var settings: SettingsStore
    @FocusState private var searchFocused: Bool

    @AppStorage(LocalRecords.Flag.hideInputMonitoringBanner.rawValue) private var hidePermissionBanner = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("検索", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17))
                    .focused($searchFocused)
                if model.multi.count > 1 {
                    Text("\(model.multi.count) 件を選択中")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 8)
            if model.holdNeedsPermission && !hidePermissionBanner {
                PermissionBanner(hide: { hidePermissionBanner = true })
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
            }
            TabBar(model: model, settings: settings)
                .padding(.horizontal, 10)
                .padding(.bottom, 4)
            if model.tab == .history {
                if settings.settings.history.temporaryMode {
                    Label("一時履歴モード中（普段の履歴とピン留めは隠れています）", systemImage: "eye.slash")
                        .font(.caption).foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14).padding(.bottom, 4)
                }
                FilterBar(model: model, settings: settings)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
            } else if model.tab == .snippets {
                FolderBar(model: model)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
            }
            Divider()
            HStack(spacing: 0) {
                Group {
                    switch model.tab {
                    case .history: list
                    case .snippets: SnippetList(model: model)
                    case .files: FileList(model: model)
                    }
                }
                .frame(minWidth: 300, maxWidth: showDetail ? (model.expanded ? 560 : 380) : .infinity)
                if showDetail {
                    Divider()
                    Group {
                        switch model.tab {
                        case .history:
                            DetailView(item: model.detail, imageURL: model.detail.flatMap(model.imageURL(for:)), ocrText: model.detailOCR,
                                       urlMeta: model.detail?.id.flatMap { model.urlMeta[$0] },
                                       rawText: model.detailRaw, cites: model.detailCites, keys: model.keyBindings)
                        case .snippets:
                            SnippetDetail(snippet: model.selectedSnippet, imageURL: model.selectedSnippet.flatMap(model.snippetImageURL))
                        case .files:
                            FileDetail(entry: model.selectedFile)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(.regularMaterial)
        .overlay {
            ZStack {
                if model.kindPickerActive || model.overlay != nil {
                    // 手元の作業に集めるため、後ろを少し暗くする
                    Color.black.opacity(0.12).transition(.opacity)
                }
                if model.kindPickerActive {
                    KindPickerOverlay(keys: settings.settings.kindFilterKeys, current: model.kindFilter)
                        .transition(Motion.overlayTransition)
                }
                switch model.overlay {
                case .saveSnippet(let draft)?:
                    SaveSnippetOverlay(model: model, draft: draft).transition(Motion.overlayTransition)
                case .template(let draft)?:
                    TemplateOverlay(model: model, draft: draft).transition(Motion.overlayTransition)
                case nil:
                    EmptyView()
                }
            }
            .animation(Motion.overlay, value: model.kindPickerActive)
            .animation(Motion.overlay, value: model.overlay != nil)
        }
        .onChange(of: model.focusToken) { searchFocused = true }
        .onAppear { searchFocused = true }
    }

    private var showDetail: Bool { settings.settings.general.showDetailPane }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    if !model.pinned.isEmpty {
                        if model.showPinned {
                            SectionLabel(title: "ピン留め", symbol: "pin.fill")
                            ForEach(model.pinned) { item in
                                row(item, number: nil)
                                    .draggable(String(item.id))
                                    .dropDestination(for: String.self) { dropped, _ in
                                        guard let first = dropped.first, let id = Int64(first) else { return false }
                                        model.movePinned(id, to: item.id)
                                        return true
                                    }
                            }
                            SectionLabel(title: "履歴", symbol: "clock")
                        } else {
                            Button {
                                model.showPinned = true
                            } label: {
                                Label("ピン留め \(model.pinned.count) 件（↑ で表示）", systemImage: "pin")
                                    .font(.caption).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                        }
                    }
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                        row(item, number: index < 9 ? index + 1 : nil)
                            .onAppear { model.loadMoreIfNeeded(currentID: item.id) }
                    }
                }
                .padding(6)
            }
            .overlay {
                if model.items.isEmpty && !(model.showPinned && !model.pinned.isEmpty) {
                    Text(model.query.isEmpty && !model.hasNarrowing ? "履歴はまだありません" : "見つかりませんでした")
                        .foregroundStyle(.secondary)
                }
            }
            .onChange(of: model.selectedID) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .onChange(of: model.scrollToken) {
                if let first = model.items.first { proxy.scrollTo(first.id, anchor: .top) }
            }
        }
    }

    private func row(_ item: ClipSummary, number: Int?) -> some View {
        ClipRow(item: item, number: number, numberPrefix: model.numberPrefix, selected: item.id == model.selectedID,
                inMulti: model.isMarked(item.id), multiOrder: model.multiOrder(of: item.id),
                expanded: model.expanded, urlMeta: model.urlMeta[item.id])
            .id(item.id)
            .onDrag { model.dragProvider(for: item) }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { if !model.isHoldClickInProgress { model.onPaste?([item.id], false) } }
            .onTapGesture { model.click(item.id, modifiers: NSEvent.modifierFlags) }
            .simultaneousGesture(TapGesture().onEnded { model.holdClick(item.id) })
    }
}

/// 履歴の項目を、ほかのアプリへドラッグで渡す（ファイルは場所、文は文として）。
@MainActor
func summaryDragProvider(for item: ClipSummary) -> NSItemProvider {
    switch item.kind {
    case .image:
        break // 画像は PanelViewModel.dragProvider が本体のファイルで渡す
    case .file:
        let urls = item.preview.split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
        if let first = urls.first, let provider = NSItemProvider(contentsOf: first) { return provider }
    default:
        break
    }
    return NSItemProvider(object: item.preview as NSString)
}

struct SectionLabel: View {
    let title: LocalizedStringKey
    let symbol: String
    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption.bold())
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.top, 4)
    }
}

/// 種類・文字数・アプリでの絞り込み。
private struct PermissionBanner: View {
    let hide: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text("入力監視が未許可のため、⌘⇧ を離しても貼りません")
                .font(.callout)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button("許可する") {
                Permissions.request(.inputMonitoring)
                Permissions.openSettings(.inputMonitoring)
            }
            .controlSize(.small)
            Button("今後出さない", action: hide)
                .controlSize(.small)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.orange.opacity(0.12)))
    }
}


