import AppKit
import Combine
import ClipKeeperCore

enum PanelTab: Equatable, CaseIterable {
    case history
    case snippets
    case files
}

struct SaveSnippetDraft: Equatable {
    var itemID: Int64
    var title: String
    var folderID: Int64?
}

struct TemplateDraft: Equatable {
    var snippet: Snippet
    var fields: [Template.Field]
    var values: [String]
    var plain: Bool
}

enum PanelOverlay: Equatable {
    case saveSnippet(SaveSnippetDraft)
    case template(TemplateDraft)
}

/// パネルの一覧・検索・絞り込み・選択の状態。一覧は必要な分だけ読み込む。
@MainActor
final class PanelViewModel: ObservableObject {
    // 検索と絞り込み
    /// 入力監視の許可がなく、押したまま選ぶ操作が止まっている（パネルの上に帯を出す）
    @Published var holdNeedsPermission = false
    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            if tab == .files { queryChangedForFiles() } else { reload() }
        }
    }
    @Published var kindFilter: ClipKind? { didSet { if kindFilter != oldValue { reload() } } }
    /// 文字数の範囲。`charTicks` の位置（0〜4）で持つ。
    @Published var charRange: ClosedRange<Int> = 0...4 { didSet { if charRange != oldValue { reload() } } }
    @Published var appFilter: String? { didSet { if appFilter != oldValue { reload() } } }
    @Published private(set) var sourceApps: [(bundleID: String, name: String, count: Int)] = []
    @Published var kindPickerActive = false

    // 一覧
    @Published private(set) var items: [ClipSummary] = []
    @Published private(set) var pinned: [ClipSummary] = []
    @Published var showPinned = false

    // 選択
    @Published var selectedID: Int64? { didSet { if selectedID != oldValue { loadDetail() } } }
    /// まとめて選んだ項目と、押したまま選ぶ途中のクリック。
    @Published private(set) var selection = PanelSelection()
    /// まとめて選んだ項目（選んだ順）。
    var multi: [Int64] { selection.multi }
    @Published private(set) var detail: ClipItem?
    /// 画像の中から読み取った文字。
    @Published private(set) var detailOCR: String?
    /// 変換前の文（自動整形や数式の読み取りで残したもの）。
    @Published private(set) var detailRaw: String?
    /// 本文の「著者 (年)」に合う文献。
    @Published private(set) var detailCites: [BibTeX.CiteCandidate] = []

    // スニペット
    @Published var tab: PanelTab = .history { didSet { if tab != oldValue { tabChanged() } } }
    @Published private(set) var folders: [SnippetFolder] = []
    /// nil は「すべて」。
    @Published var folderID: Int64? { didSet { if folderID != oldValue { reloadSnippets() } } }
    @Published private(set) var snippets: [Snippet] = []
    @Published var selectedSnippetID: Int64?
    // 最近のファイル
    @Published private(set) var recentFiles: [RecentFiles.Entry] = []
    @Published var selectedFileID: String?
    /// URL のページの題名など（見えている分だけ）。
    @Published private(set) var urlMeta: [Int64: ClipStore.URLMeta] = [:]

    /// パネルの上に重ねる入力欄（スニペットへの登録、テンプレートの穴埋め）。
    @Published var overlay: PanelOverlay?

    @Published var expanded = false
    @Published var focusToken = 0
    @Published var scrollToken = 0

    /// 目盛り: 0、100、1K、5K、無制限。
    static let charTicks: [Int?] = [0, 100, 1000, 5000, nil]
    static let charTickLabels = ["0", "100", "1K", "5K", "∞"]

    let pageSize = 60
    private let store: ClipStore
    let snippetStore: SnippetStore
    private let queue = DispatchQueue(label: "ClipKeeper.search", qos: .userInitiated)
    private var generation = 0
    private var canLoadMore = false
    private var isLoadingMore = false
    private var detailGeneration = 0
    private var keepSelectionOnReload = false
    /// 最初の結果が届く前に動かした分（押したまま選ぶ操作が速いとき用）。
    private var pendingMove = 0
    private var awaitingFirstResults = false

    var onResultsApplied: (() -> Void)?
    var onPaste: (([Int64], Bool) -> Void)?
    var onPasteSnippet: ((Snippet, Bool) -> Void)?
    var onCommitTemplate: ((TemplateDraft) -> Void)?
    var onPasteFile: ((URL) -> Void)?

    private let settingsStore: SettingsStore
    private var settings: AppSettings { settingsStore.settings }

    init(store: ClipStore, snippets: SnippetStore, settingsStore: SettingsStore) {
        self.store = store
        self.snippetStore = snippets
        self.settingsStore = settingsStore
    }

    var temporaryMode: Bool { settings.history.temporaryMode }
    var keyBindings: KeyBindings { settings.keyBindings }
    /// 行の番号の前に付ける修飾キー（⌘1 など）。キーの割り当ての表から取る。
    var numberPrefix: String { keyBindings[.pasteNth]?.modifiers.symbols ?? "" }

    /// 画像とファイルを、ほかのアプリへドラッグで渡す。
    func dragProvider(for item: ClipSummary) -> NSItemProvider {
        if item.kind == .image, let full = try? store.item(id: item.id), let url = store.imageURL(for: full),
           let provider = NSItemProvider(contentsOf: url) {
            return provider
        }
        return summaryDragProvider(for: item)
    }

    // MARK: - 読み込み

    func filter(pinned: Bool) -> ClipFilter {
        let lower = Self.charTicks[charRange.lowerBound] ?? 0
        let upper = Self.charTicks[charRange.upperBound]
        return ClipFilter(
            query: query,
            kinds: kindFilter.map { [$0] },
            minChars: lower > 0 ? lower : nil,
            maxChars: upper,
            sourceBundleIDs: appFilter.map { [$0] },
            temporary: temporaryMode,
            pinned: pinned)
    }

    var hasNarrowing: Bool { kindFilter != nil || charRange != 0...4 || appFilter != nil }

    func clearNarrowing() {
        kindFilter = nil
        charRange = 0...4
        appFilter = nil
    }

    /// パネルを開くたびに呼ぶ。
    func resetForOpen(tab newTab: PanelTab = .history) {
        overlay = nil
        tab = newTab
        showPinned = false
        expanded = false
        selection.clearForOpen()
        kindPickerActive = false
        pendingMove = 0
        awaitingFirstResults = true
        if query.isEmpty { reload() } else { query = "" }
        loadSourceApps()
    }

    func reload(keepSelection: Bool = false) {
        if tab == .files {
            reloadFiles()
            if awaitingFirstResults { awaitingFirstResults = false }
            return
        }
        if tab == .snippets {
            reloadSnippets()
            if awaitingFirstResults { awaitingFirstResults = false }
            return
        }
        generation += 1
        let gen = generation
        keepSelectionOnReload = keepSelection
        let mainFilter = filter(pinned: false)
        let pinFilter = filter(pinned: true)
        let limit = pageSize
        let store = self.store
        queue.async { [weak self] in
            var result: [ClipSummary] = []
            var pins: [ClipSummary] = []
            do {
                result = try store.summaries(filter: mainFilter, limit: limit)
                pins = try store.summaries(filter: pinFilter, limit: 500)
            } catch {
                AppLog.error("一覧の読み込みに失敗: \(error)")
            }
            DispatchQueue.main.async {
                guard let self, gen == self.generation else { return }
                self.apply(items: result, pinned: pins, canLoadMore: result.count == limit)
            }
        }
    }

    private func apply(items newItems: [ClipSummary], pinned newPinned: [ClipSummary], canLoadMore more: Bool) {
        let previous = selectedID
        items = newItems
        pinned = newPinned
        canLoadMore = more
        selection.retain(Set(newItems.map(\.id) + newPinned.map(\.id)))
        if keepSelectionOnReload, let previous, visibleIDs.contains(previous) {
            selectedID = previous
        } else {
            selectedID = newItems.first?.id ?? (showPinned ? newPinned.first?.id : nil)
            scrollToken += 1
        }
        keepSelectionOnReload = false
        loadURLMeta(for: newItems + newPinned)
        if awaitingFirstResults {
            awaitingFirstResults = false
            if pendingMove != 0 {
                let delta = pendingMove
                pendingMove = 0
                moveSelection(by: delta)
            }
        }
        onResultsApplied?()
    }

    func loadMoreIfNeeded(currentID: Int64) {
        guard canLoadMore, !isLoadingMore,
              let index = items.firstIndex(where: { $0.id == currentID }), index >= items.count - 15 else { return }
        isLoadingMore = true
        let gen = generation
        let filter = self.filter(pinned: false)
        let offset = items.count
        let limit = pageSize
        let store = self.store
        queue.async { [weak self] in
            let more = (try? store.summaries(filter: filter, limit: limit, offset: offset)) ?? []
            DispatchQueue.main.async {
                guard let self else { return }
                self.isLoadingMore = false
                guard gen == self.generation else { return }
                self.items += more
                self.canLoadMore = more.count == limit
                self.loadURLMeta(for: more)
            }
        }
    }

    private let backgroundQueue = DispatchQueue(label: "ClipKeeper.panel.background", qos: .utility)
    private var sourceAppsLoadedAt = Date.distantPast

    /// コピー元のアプリの一覧。検索を待たせないよう別の列で、30秒に1回まで読む。
    func loadSourceApps() {
        guard Date().timeIntervalSince(sourceAppsLoadedAt) > 30 else { return }
        sourceAppsLoadedAt = Date()
        let store = self.store
        backgroundQueue.async { [weak self] in
            let apps = (try? store.sourceApps()) ?? []
            DispatchQueue.main.async { self?.sourceApps = apps }
        }
    }

    // MARK: - 選択

    /// 上から順に見えている項目（ピン留めを開いていればそれが先）。
    var visibleIDs: [Int64] { (showPinned ? pinned.map(\.id) : []) + items.map(\.id) }

    var selected: ClipSummary? { (pinned + items).first { $0.id == selectedID } }

    func moveSelection(by delta: Int, extend: Bool = false) {
        if tab == .files {
            let list = visibleFiles
            guard !list.isEmpty else { return }
            let current = list.firstIndex { $0.id == selectedFileID } ?? -1
            selectedFileID = list[min(max(current + delta, 0), list.count - 1)].id
            return
        }
        if tab == .snippets {
            guard !snippets.isEmpty else { return }
            let current = snippets.firstIndex { $0.id == selectedSnippetID } ?? -1
            selectedSnippetID = snippets[min(max(current + delta, 0), snippets.count - 1)].id
            return
        }
        if awaitingFirstResults {
            pendingMove += delta
            return
        }
        // 一番上より上へ動かすと、ピン留めした項目が出る。
        if !showPinned, delta < 0, !pinned.isEmpty, selectedID == nil || selectedID == items.first?.id {
            showPinned = true
            if !extend { selection.clearMulti() }
            selectedID = pinned.last?.id
            return
        }
        let next = selection.move(from: selectedID, by: delta, in: visibleIDs, extend: extend)
        guard let next else { return }
        selectedID = next
        loadMoreIfNeeded(currentID: next)
    }

    /// 押したまま選ぶ操作が始まった、または終わった。
    func setHoldActive(_ active: Bool) {
        selection.setHold(active)
    }

    /// 押したまま選んでいる途中のクリック。すぐ届くように、ダブルクリックの判定を待たずに呼ぶ。
    func holdClick(_ id: Int64) {
        selection.holdClick(id, now: ProcessInfo.processInfo.systemUptime)
    }

    /// 押したまま選ぶ途中のクリックのすぐあとに届く、ふつうのクリックとダブルクリックは無視する。
    var isHoldClickInProgress: Bool {
        selection.suppressesNormalClick(now: ProcessInfo.processInfo.systemUptime)
    }

    func click(_ id: Int64, modifiers: NSEvent.ModifierFlags) {
        selectedID = selection.click(id, current: selectedID, modifiers: Modifiers(modifiers),
                                     in: visibleIDs, now: ProcessInfo.processInfo.systemUptime)
    }

    /// 押したまま選ぶ操作を終え、貼る項目を返す（途中でクリックした項目か、今の項目）。
    func finishHold() -> [Int64] {
        selection.finishHold(current: selectedID)
    }

    /// 操作の対象（まとめて選んでいればそれ、なければ今の項目）。
    var targetIDs: [Int64] { selection.targets(current: selectedID) }

    func multiOrder(of id: Int64) -> Int? { selection.order(of: id) }

    func isMarked(_ id: Int64) -> Bool { selection.isMarked(id) }

    func item(atVisibleIndex n: Int) -> ClipSummary? {
        n >= 1 && n <= items.count ? items[n - 1] : nil
    }

    // MARK: - 操作

    func deleteSelected() {
        let ids = targetIDs
        guard !ids.isEmpty else { return }
        let ordered = visibleIDs
        let index = selectedID.flatMap { ordered.firstIndex(of: $0) } ?? 0
        do {
            try store.delete(ids: ids)
        } catch {
            AppLog.error("削除に失敗: \(error)")
            return
        }
        items.removeAll { ids.contains($0.id) }
        pinned.removeAll { ids.contains($0.id) }
        selection.clearMulti()
        let remaining = visibleIDs
        selectedID = remaining.isEmpty ? nil : remaining[min(index, remaining.count - 1)]
    }

    func togglePin() {
        let ids = targetIDs
        guard !ids.isEmpty else { return }
        let allPinned = ids.allSatisfy { id in pinned.contains { $0.id == id } }
        do {
            try store.setPinned(!allPinned, ids: ids)
        } catch {
            AppLog.error("ピン留めに失敗: \(error)")
            return
        }
        if !allPinned { showPinned = true }
        reload(keepSelection: true)
    }

    /// ドラッグで並べ替えた。`dragged` を `target` の位置へ動かす。
    func movePinned(_ dragged: Int64, to target: Int64) {
        guard dragged != target, let from = pinned.firstIndex(where: { $0.id == dragged }),
              let to = pinned.firstIndex(where: { $0.id == target }) else { return }
        var list = pinned
        let item = list.remove(at: from)
        list.insert(item, at: to)
        pinned = list
        let ids = list.map(\.id)
        let store = self.store
        queue.async {
            do { try store.reorderPinned(ids) } catch { AppLog.error("並べ替えに失敗: \(error)") }
        }
    }

    private func loadDetail() {
        detailGeneration += 1
        let gen = detailGeneration
        guard let id = selectedID else { detail = nil; return }
        let store = self.store
        let academic = settings.academic
        queue.async { [weak self] in
            let item = try? store.item(id: id)
            let ocr = item?.kind == .image ? (try? store.ocrText(clipID: id)) ?? nil : nil
            let raw = (try? store.rawText(clipID: id)) ?? nil
            var cites: [BibTeX.CiteCandidate] = []
            if let item, item.kind == .text, item.text.count < 5000,
               let library = CitationLibrary.shared.entries(for: academic) {
                cites = BibTeX.findCitations(in: item.text, library: library)
            }
            DispatchQueue.main.async {
                guard let self, gen == self.detailGeneration else { return }
                self.detail = item
                self.detailOCR = ocr
                self.detailRaw = raw
                self.detailCites = cites
            }
        }
    }

    func imageURL(for item: ClipItem) -> URL? { store.imageURL(for: item) }

    // MARK: - URL の情報

    private func loadURLMeta(for list: [ClipSummary]) {
        let ids = list.filter { $0.kind == .url && urlMeta[$0.id] == nil }.map(\.id)
        guard !ids.isEmpty else { return }
        let store = self.store
        backgroundQueue.async { [weak self] in
            let metas = (try? store.urlMeta(clipIDs: ids)) ?? [:]
            DispatchQueue.main.async { self?.urlMeta.merge(metas) { _, new in new } }
        }
    }

    func refreshURLMeta() {
        urlMeta = [:]
        loadURLMeta(for: items + pinned)
    }

    // MARK: - 最近のファイル

    func reloadFiles() {
        let recent = settings.recentFiles
        backgroundQueue.async { [weak self] in
            let list = RecentFiles.list(folders: recent.folderURLs, limit: recent.limit)
            DispatchQueue.main.async {
                guard let self else { return }
                self.recentFiles = list
                if !self.visibleFiles.contains(where: { $0.id == self.selectedFileID }) {
                    self.selectedFileID = self.visibleFiles.first?.id
                }
                self.onResultsApplied?()
            }
        }
    }

    /// 検索語で名前を絞った最近のファイル。
    var visibleFiles: [RecentFiles.Entry] {
        let tokens = query.lowercased().split(whereSeparator: { $0.isWhitespace })
        guard !tokens.isEmpty else { return recentFiles }
        return recentFiles.filter { e in
            let name = e.url.lastPathComponent.lowercased()
            return tokens.allSatisfy { name.contains($0) }
        }
    }

    var selectedFile: RecentFiles.Entry? { visibleFiles.first { $0.id == selectedFileID } }

    func file(atVisibleIndex n: Int) -> RecentFiles.Entry? {
        let list = visibleFiles
        return n >= 1 && n <= list.count ? list[n - 1] : nil
    }

    func cycleTab(by delta: Int) {
        let all = PanelTab.allCases
        let i = all.firstIndex(of: tab) ?? 0
        tab = all[(i + delta + all.count) % all.count]
    }

    func historyItem(id: Int64) -> ClipItem? { try? store.item(id: id) }

    // MARK: - スニペット

    private func tabChanged() {
        selection.clearMulti()
        if tab == .snippets { reloadFolders() }
        reload()
    }

    /// 検索語が変わったとき、ファイルのタブでは読み直さず絞るだけ。
    func queryChangedForFiles() {
        if !visibleFiles.contains(where: { $0.id == selectedFileID }) { selectedFileID = visibleFiles.first?.id }
    }

    func reloadFolders() {
        folders = (try? snippetStore.folders()) ?? []
        if let folderID, !folders.contains(where: { $0.id == folderID }) { self.folderID = nil }
    }

    func reloadSnippets() {
        guard tab == .snippets else { return }
        let list = (try? snippetStore.snippets(folderId: folderID, query: query)) ?? []
        snippets = list
        if selectedSnippetID == nil || !list.contains(where: { $0.id == selectedSnippetID }) {
            selectedSnippetID = list.first?.id
        }
        onResultsApplied?()
    }

    var selectedSnippet: Snippet? { snippets.first { $0.id == selectedSnippetID } }

    func snippet(atVisibleIndex n: Int) -> Snippet? {
        n >= 1 && n <= snippets.count ? snippets[n - 1] : nil
    }

    /// 「すべて」とフォルダを順に切り替える。
    func switchFolder(by delta: Int) {
        let options: [Int64?] = [nil] + folders.map(\.id)
        let i = options.firstIndex { $0 == folderID } ?? 0
        folderID = options[(i + delta + options.count) % options.count]
    }

    func snippetImageURL(_ s: Snippet) -> URL? { snippetStore.imageURL(for: s) }

    /// ⌘S: 選んでいる履歴の項目をスニペットに登録する欄を出す。
    func beginSaveSnippet() {
        guard tab == .history, let id = selectedID, let item = try? store.item(id: id) else { return }
        reloadFolders()
        let title = item.kind == .image ? String(localized: "画像") : Snippet.defaultTitle(for: item.text)
        overlay = .saveSnippet(SaveSnippetDraft(itemID: id, title: title,
                                                folderID: folderID ?? folders.first?.id))
    }

    func commitSaveSnippet(_ draft: SaveSnippetDraft) {
        overlay = nil
        guard let folderID = draft.folderID, let item = try? store.item(id: draft.itemID) else { return }
        do {
            if item.kind == .image, let url = store.imageURL(for: item), let png = try? Data(contentsOf: url) {
                try snippetStore.createImage(folderId: folderID, title: draft.title, png: png)
            } else {
                try snippetStore.createText(folderId: folderID, title: draft.title, text: item.text)
            }
            AppLog.info("スニペットに登録しました")
        } catch {
            AppLog.error("スニペットの登録に失敗: \(error)")
        }
    }
}
