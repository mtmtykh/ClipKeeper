import AppKit
import ClipKeeperCore

/// 選んだ項目をクリップボードに書き込み、元のアプリへ ⌘V を送る。
@MainActor
final class PasteService {
    private let store: ClipStore
    private let settingsStore: SettingsStore
    private let monitor: ClipboardMonitor
    private var settings: AppSettings { settingsStore.settings }

    init(store: ClipStore, settingsStore: SettingsStore, monitor: ClipboardMonitor) {
        self.store = store
        self.settingsStore = settingsStore
        self.monitor = monitor
    }

    /// 1つなら項目のまま、複数なら選んだ順に区切りを挟んで文字としてつなげて貼る。
    func paste(itemIDs: [Int64], plainText: Bool = false, to target: NSRunningApplication?) {
        let items = (try? store.items(ids: itemIDs)) ?? []
        guard !items.isEmpty else { return }
        let pb = NSPasteboard.general
        let saved = settings.general.restoreClipboardAfterPaste ? snapshot(pb) : nil

        // 読み取った数式は、貼り先のアプリに合う形（LaTeX か記号の文字）にする。
        let formulas = (try? store.formulas(clipIDs: items.compactMap(\.id))) ?? [:]
        let academic = settings.academic
        func text(of item: ClipItem) -> String {
            guard let id = item.id, let f = formulas[id] else { return item.text }
            // 記号の文字は、保存したものではなく LaTeX から作り直す（変換の直しが前の項目にも効くように）
            let unicode = f.latex.isEmpty ? f.unicode : MathSymbols.toUnicode(f.latex)
            return academic.formulaText(latex: f.latex, unicode: unicode, forTarget: target?.bundleIdentifier)
        }

        if items.count == 1, items[0].id.flatMap({ formulas[$0] }) == nil {
            write(items[0], plainText: plainText, to: pb)
        } else {
            // 画像は文字にできないので、つなげるときは除く。
            let joined = items.filter { $0.kind != .image }.map(text(of:))
                .joined(separator: settings.general.multiPasteSeparator)
            pb.clearContents()
            pb.declareTypes([.string, PasteboardReader.ownMarkerType], owner: nil)
            pb.setString(joined, forType: .string)
            pb.setData(Data(), forType: PasteboardReader.ownMarkerType)
        }
        monitor.skipCurrentChange()
        sendPaste(to: target, restoring: saved, pasteboard: pb)
        if items.contains(where: { $0.id.flatMap { formulas[$0] } != nil }) {
            OfficeFormulaHint.afterPasting(latex: academic.formulaOutput(forTarget: target?.bundleIdentifier) == .latex, to: target)
        }
    }

    /// 文字を貼る（スニペットとテンプレート用）。
    func pasteText(_ text: String, to target: NSRunningApplication?) {
        let pb = NSPasteboard.general
        let saved = settings.general.restoreClipboardAfterPaste ? snapshot(pb) : nil
        pb.clearContents()
        pb.declareTypes([.string, PasteboardReader.ownMarkerType], owner: nil)
        pb.setString(text, forType: .string)
        pb.setData(Data(), forType: PasteboardReader.ownMarkerType)
        monitor.skipCurrentChange()
        sendPaste(to: target, restoring: saved, pasteboard: pb)
    }

    /// 画像のファイルを画像として貼る（スニペット用）。
    func pasteImageFile(_ url: URL, to target: NSRunningApplication?) {
        guard let png = try? Data(contentsOf: url) else { return }
        let pb = NSPasteboard.general
        let saved = settings.general.restoreClipboardAfterPaste ? snapshot(pb) : nil
        pb.clearContents()
        pb.declareTypes([.png, .tiff, PasteboardReader.ownMarkerType], owner: nil)
        pb.setData(png, forType: .png)
        if let tiff = NSImage(data: png)?.tiffRepresentation { pb.setData(tiff, forType: .tiff) }
        pb.setData(Data(), forType: PasteboardReader.ownMarkerType)
        monitor.skipCurrentChange()
        sendPaste(to: target, restoring: saved, pasteboard: pb)
    }

    /// 編集した画像を、その形式のまま貼る（読めないアプリのため TIFF も添える）。
    func pasteImageData(_ data: Data, type: String, to target: NSRunningApplication?) {
        let pb = NSPasteboard.general
        let saved = settings.general.restoreClipboardAfterPaste ? snapshot(pb) : nil
        pb.clearContents()
        let pbType = NSPasteboard.PasteboardType(type)
        var types: [NSPasteboard.PasteboardType] = [pbType]
        if pbType != .tiff { types.append(.tiff) }
        types.append(PasteboardReader.ownMarkerType)
        pb.declareTypes(types, owner: nil)
        pb.setData(data, forType: pbType)
        if pbType != .tiff, let tiff = NSImage(data: data)?.tiffRepresentation { pb.setData(tiff, forType: .tiff) }
        pb.setData(Data(), forType: PasteboardReader.ownMarkerType)
        monitor.skipCurrentChange()
        sendPaste(to: target, restoring: saved, pasteboard: pb)
    }

    /// ファイルを貼る（最近のファイル用）。
    func pasteFiles(_ urls: [URL], to target: NSRunningApplication?) {
        let pb = NSPasteboard.general
        let saved = settings.general.restoreClipboardAfterPaste ? snapshot(pb) : nil
        pb.clearContents()
        pb.writeObjects(urls as [NSURL])
        pb.addTypes([PasteboardReader.ownMarkerType], owner: nil)
        pb.setData(Data(), forType: PasteboardReader.ownMarkerType)
        monitor.skipCurrentChange()
        sendPaste(to: target, restoring: saved, pasteboard: pb)
    }

    private func sendPaste(to target: NSRunningApplication?, restoring saved: Snapshot?, pasteboard pb: NSPasteboard) {
        guard Permissions.isGranted(.accessibility) else {
            // 許可がなければ貼り付けだけ止める。中身はクリップボードに入っている。
            PermissionPrompter.explain(.accessibility)
            return
        }
        if let target, !target.isActive { target.activate() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            Self.sendCommandV()
            if let saved {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    self.restore(saved, to: pb)
                }
            }
        }
    }

    /// 項目をクリップボードに書き込む（貼り付けずにコピーだけするときも使う）。
    func write(_ item: ClipItem, plainText: Bool, to pb: NSPasteboard) {
        pb.clearContents()
        let marker = PasteboardReader.ownMarkerType
        switch item.kind {
        case .text:
            if !plainText, let rich = item.richData, let richType = item.richType {
                let type = NSPasteboard.PasteboardType(richType)
                pb.declareTypes([type, .string, marker], owner: nil)
                pb.setData(rich, forType: type)
            } else {
                pb.declareTypes([.string, marker], owner: nil)
            }
            pb.setString(item.text, forType: .string)
        case .url:
            pb.declareTypes([.string, .URL, marker], owner: nil)
            pb.setString(item.text, forType: .string)
            pb.setString(item.text, forType: .URL)
        case .color:
            pb.declareTypes([.string, marker], owner: nil)
            pb.setString(item.text, forType: .string)
        case .file:
            pb.writeObjects(item.fileURLs as [NSURL])
            pb.addTypes([marker], owner: nil)
        case .image:
            guard let url = store.imageURL(for: item), let png = try? Data(contentsOf: url) else { return }
            pb.declareTypes([.png, .tiff, marker], owner: nil)
            pb.setData(png, forType: .png)
            if let tiff = NSImage(data: png)?.tiffRepresentation { pb.setData(tiff, forType: .tiff) }
        }
        pb.setData(Data(), forType: marker)
    }

    static func sendCommandV() {
        // 自分専用の状態で作る。押している修飾キー（押したまま選ぶ途中の ⌘⇧ など）が ⌘V に混ざらないようにするため。
        let source = CGEventSource(stateID: .privateState)
        let vKey = CGKeyCode(KeyCodes.v)
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private typealias Snapshot = [[(NSPasteboard.PasteboardType, Data)]]

    private func snapshot(_ pb: NSPasteboard) -> Snapshot {
        (pb.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
    }

    private func restore(_ snapshot: Snapshot, to pb: NSPasteboard) {
        guard !snapshot.isEmpty else { return }
        pb.clearContents()
        let items = snapshot.enumerated().map { index, entries -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in entries { item.setData(data, forType: type) }
            if index == 0 { item.setData(Data(), forType: PasteboardReader.ownMarkerType) }
            return item
        }
        pb.writeObjects(items)
        monitor.skipCurrentChange()
    }
}


/// Word と PowerPoint に数式を貼ったとき、数式に組み立てる手順を最初の数回だけ知らせる。
@MainActor
enum OfficeFormulaHint {
    static let officeApps: [String: String] = [
        "com.microsoft.Word": "Word", "com.microsoft.Powerpoint": "PowerPoint",
    ]
    static let limit = 3

    static func afterPasting(latex: Bool, to target: NSRunningApplication?) {
        guard let id = target?.bundleIdentifier, let app = officeApps[id] else { return }
        guard LocalRecords().incrementIfBelow(.officeFormulaHintCount, limit: limit) else { return }
        let steps = latex
            ? String(localized: "\(app) で数式にするには: 貼った文を選んで ⌃= → 数式タブで「LaTeX」→「変換」→「表示形式」")
            : String(localized: "\(app) で数式にするには: 貼った文を選んで ⌃= →「変換」→「表示形式」")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { Toast.show(steps, kind: .info) }
    }
}
