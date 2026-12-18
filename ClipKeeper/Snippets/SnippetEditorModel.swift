import AppKit
import Combine
import UniformTypeIdentifiers
import ClipKeeperCore

/// スニペットの編集画面の状態。左にフォルダと項目の一覧、右に選んだものの編集欄。
/// 編集した中身は、打つのをやめて少したつと自動で保存する。
@MainActor
final class SnippetEditorModel: ObservableObject {
    typealias Node = SnippetOutline.Node

    let store: SnippetStore
    /// フォルダを開くキーは、設定のキーの割り当ての表に入れる。
    let settingsStore: SettingsStore
    @Published private(set) var folders: [SnippetFolder] = []
    @Published private(set) var snippetsByFolder: [Int64: [Snippet]] = [:]
    @Published private(set) var outline = SnippetOutline(groups: [])
    /// 開いているフォルダ。
    @Published var expanded: Set<Int64> = []
    @Published var selection: Node? {
        didSet { if selection != oldValue { selectionChanged(from: oldValue) } }
    }
    // 右の編集欄
    @Published var draftTitle = "" { didSet { if draftTitle != oldValue { scheduleSave() } } }
    @Published var draftText = "" { didSet { if draftText != oldValue { scheduleSave() } } }
    @Published var folderName = "" { didSet { if folderName != oldValue { scheduleSave() } } }
    /// 読み込みなどの結果の一言。
    @Published var message: String?
    /// 本文の欄の、カーソルの位置に文字を入れる（本文の欄が自分を登録する）。
    var insertIntoText: ((_ text: String, _ selectInner: Range<Int>?) -> Void)?

    private var saveWork: DispatchWorkItem?
    private var dirty = false
    private var observer: NSObjectProtocol?

    init(store: SnippetStore, settingsStore: SettingsStore) {
        self.store = store
        self.settingsStore = settingsStore
        reload()
        expanded = Set(folders.compactMap(\.id))
        observer = NotificationCenter.default.addObserver(forName: .snippetsDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    // MARK: - 読み込み

    var rows: [SnippetOutline.Row] { outline.rows(expanded: expanded) }

    func folder(_ id: Int64) -> SnippetFolder? { folders.first { $0.id == id } }

    func snippet(_ id: Int64) -> Snippet? {
        guard let f = outline.folder(of: id) else { return nil }
        return snippetsByFolder[f]?.first { $0.id == id }
    }

    var selectedSnippet: Snippet? {
        if case .snippet(let id) = selection { return snippet(id) }
        return nil
    }

    var selectedFolder: SnippetFolder? {
        if case .folder(let id) = selection { return folder(id) }
        return nil
    }

    /// 新しい項目を入れるフォルダ（選んでいるフォルダ、選んでいる項目のフォルダ、なければ最初のフォルダ）。
    var targetFolderID: Int64? {
        switch selection {
        case .folder(let id): return id
        case .snippet(let id): return outline.folder(of: id)
        case nil: return folders.first?.id
        }
    }

    /// 保存したもので一覧を作り直す。編集中の文は変えない。
    func reload() {
        folders = (try? store.folders()) ?? []
        var byFolder: [Int64: [Snippet]] = [:]
        for f in folders { if let id = f.id { byFolder[id] = (try? store.snippets(folderId: id)) ?? [] } }
        snippetsByFolder = byFolder
        outline = SnippetOutline(groups: folders.compactMap { f in
            f.id.map { SnippetOutline.Group(folderID: $0, snippetIDs: (byFolder[$0] ?? []).compactMap(\.id)) }
        })
        // 消えたものを選んでいたら外す
        switch selection {
        case .folder(let id) where folder(id) == nil: selection = nil
        case .snippet(let id) where snippet(id) == nil: selection = nil
        default: break
        }
    }

    // MARK: - 選ぶ

    private func selectionChanged(from old: Node?) {
        saveNow(for: old)
        loadDraft()
    }

    private func loadDraft() {
        saveWork?.cancel()
        let s = selectedSnippet
        draftTitle = s?.title ?? ""
        draftText = s?.text ?? ""
        folderName = selectedFolder?.name ?? ""
        dirty = false
    }

    // MARK: - 保存

    private func scheduleSave() {
        dirty = true
        saveWork?.cancel()
        let node = selection
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.saveNow(for: node) }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// 編集中の文を、今すぐ保存する（窓を閉じるときや、別のものを選んだとき）。
    func saveNow() { saveNow(for: selection) }

    private func saveNow(for node: Node?) {
        saveWork?.cancel()
        guard dirty, let node else { return }
        dirty = false
        switch node {
        case .snippet(let id):
            guard var s = snippet(id), s.title != draftTitle || (s.kind == .text && s.text != draftText) else { return }
            s.title = draftTitle
            if s.kind == .text { s.text = draftText }
            try? store.update(s)
        case .folder(let id):
            let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, folder(id)?.name != name else { return }
            try? store.renameFolder(id: id, to: name)
        }
        reload()
    }

    // MARK: - 足す、消す

    func addSnippet() {
        saveNow()
        guard let folderID = targetFolderID,
              let s = try? store.createText(folderId: folderID, title: String(localized: "新しいスニペット"), text: "") else { return }
        reload()
        expanded.insert(folderID)
        selection = s.id.map { .snippet($0) }
    }

    func addImage() {
        saveNow()
        guard let folderID = targetFolderID else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url),
              let processed = ImageTools.process(data),
              let s = try? store.createImage(folderId: folderID, title: url.deletingPathExtension().lastPathComponent, png: processed.png)
        else { return }
        reload()
        expanded.insert(folderID)
        selection = s.id.map { .snippet($0) }
    }

    func addFolder() {
        saveNow()
        guard let f = try? store.createFolder(name: String(localized: "新しいフォルダ")), let id = f.id else { return }
        reload()
        expanded.insert(id)
        selection = .folder(id)
    }

    var canDelete: Bool {
        switch selection {
        case .snippet: return true
        case .folder: return folders.count > 1
        case nil: return false
        }
    }

    func deleteSelected() {
        switch selection {
        case .snippet(let id):
            try? store.delete(id: id)
            selection = nil
            reload()
        case .folder(let id):
            guard folders.count > 1, let f = folder(id) else { NSSound.beep(); return }
            let count = snippetsByFolder[id]?.count ?? 0
            if count > 0 {
                let alert = NSAlert()
                alert.messageText = String(localized: "フォルダ「\(f.name)」を削除しますか？")
                alert.informativeText = String(localized: "中のスニペット \(count) 件も消えます。元に戻せません。")
                alert.addButton(withTitle: String(localized: "削除"))
                alert.addButton(withTitle: String(localized: "キャンセル"))
                guard alert.runModal() == .alertFirstButtonReturn else { return }
            }
            try? store.deleteFolder(id: id)
            settingsStore.settings.keyBindings.setSnippetFolderShortcut(nil, uuid: f.uuid)
            selection = nil
            reload()
        case nil:
            break
        }
    }

    // MARK: - フォルダを開くキー

    func folderShortcut(_ folder: SnippetFolder) -> Shortcut? {
        settingsStore.settings.keyBindings.snippetFolderShortcut(uuid: folder.uuid)
    }

    /// フォルダを開くキーを決める。ほかの全体のキーやフォルダと重なるときは、どちらを残すか聞く。
    func setFolderShortcut(_ shortcut: Shortcut?, for folder: SnippetFolder) {
        var bindings = settingsStore.settings.keyBindings
        if let shortcut {
            let (actions, folderUUIDs) = bindings.conflicts(assigningFolder: shortcut, uuid: folder.uuid)
            if !actions.isEmpty || !folderUUIDs.isEmpty {
                let names = actions.map(\.title)
                    + folderUUIDs.compactMap { uuid in folders.first { $0.uuid == uuid }.map { String(localized: "フォルダ「\($0.name)」") } }
                let alert = NSAlert()
                alert.messageText = String(localized: "\(shortcut.displayString) は「\(names.joined(separator: String(localized: "、")))」にも割り当てられています")
                alert.informativeText = String(localized: "このフォルダに割り当てると、あちらの割り当ては外れます。")
                alert.addButton(withTitle: String(localized: "このフォルダに割り当てる"))
                alert.addButton(withTitle: String(localized: "やめる"))
                guard alert.runModal() == .alertFirstButtonReturn else { return }
                for a in actions { bindings[a] = nil }
                for uuid in folderUUIDs { bindings.setSnippetFolderShortcut(nil, uuid: uuid) }
            }
        }
        bindings.setSnippetFolderShortcut(shortcut, uuid: folder.uuid)
        settingsStore.settings.keyBindings = bindings
        objectWillChange.send()
    }

    // MARK: - 並べ替え

    func toggle(_ folderID: Int64) {
        if expanded.contains(folderID) { expanded.remove(folderID) } else { expanded.insert(folderID) }
    }

    /// 左の一覧でドラッグして動かした。項目はほかのフォルダへも動かせる。
    func move(_ offsets: IndexSet, to destination: Int) {
        saveNow()
        var o = outline
        guard let result = o.move(offsets, to: destination, expanded: expanded) else { NSSound.beep(); return }
        if let order = result.folderOrder { try? store.reorderFolders(order) }
        for (id, folderID) in result.movedToFolder {
            guard var s = snippet(id) else { continue }
            s.folderId = folderID
            try? store.update(s)
        }
        for (_, ids) in result.snippetOrders { try? store.reorder(ids) }
        reload()
    }

    /// 選んでいる項目を、別のフォルダの最後へ移す。
    func moveSelected(to folderID: Int64) {
        guard var s = selectedSnippet, s.folderId != folderID else { return }
        saveNow()
        s.folderId = folderID
        try? store.update(s)
        try? store.reorder(((snippetsByFolder[folderID] ?? []).compactMap(\.id)) + [s.id].compactMap { $0 })
        reload()
        expanded.insert(folderID)
    }

    // MARK: - 読み込みと書き出し

    /// ClipKeeper の JSON と、Clipy の XML を読み込む。
    func importFile() {
        saveNow()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json, .xml]
        panel.message = String(localized: "ClipKeeper で書き出した JSON か、Clipy で書き出した XML を選んでください")
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
        do {
            if ClipySnippetImport.looksLikeClipy(data) {
                let r = try ClipySnippetImport.add(try ClipySnippetImport.parse(data), to: store)
                message = String(localized: "Clipy から読み込みました（フォルダ \(r.folders)、スニペット \(r.snippets)）")
            } else {
                let r = try store.merge(try SnippetArchive.decode(data))
                message = String(localized: "読み込みました（追加 \(r.added)、更新 \(r.updated)、削除 \(r.deleted)）")
            }
            reload()
            expanded.formUnion(folders.compactMap(\.id))
        } catch {
            message = String(localized: "読み込めませんでした（スニペットのファイルではないか、新しいバージョンのファイルです）")
        }
    }

    func exportFile() {
        saveNow()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "ClipKeeper-snippets.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.exportArchive().encoded().write(to: url, options: .atomic)
            message = String(localized: "書き出しました: \(url.lastPathComponent)")
        } catch {
            message = String(localized: "書き出せませんでした: \(error.localizedDescription)")
        }
    }

    // MARK: - 穴埋め

    /// 本文の欄のカーソルの位置に、穴埋めの記法を入れる。入力欄なら、名前の所を選んだ状態にする。
    func insertField() {
        let name = String(localized: "名前")
        insertIntoText?("{{\(name)}}", 2..<(2 + name.utf16.count))
    }

    func insertToken(_ token: String) {
        insertIntoText?("{{\(token)}}", nil)
    }

    /// 貼ったときの見え方（入力欄は［名前］、日付と時刻は今、クリップボードは今の中身）。
    var preview: String {
        let fields = Template.fields(in: draftText)
        var values: [String: String] = [:]
        for f in fields where f.defaultValue == nil { values[f.name] = "［\(f.name)］" }
        let clip = NSPasteboard.general.string(forType: .string).map { String($0.prefix(80)) }
        return Template.render(draftText, values: values, clipboard: clip, locale: Locale.current)
    }
}
