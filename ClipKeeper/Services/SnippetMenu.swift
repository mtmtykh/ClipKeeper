import AppKit
import ClipKeeperCore

/// スニペットのフォルダを開くキーで、そのフォルダのスニペットをカーソルの位置に一覧で出す（Clipy と同じ形）。
/// 1〜9 の数字キーか、クリックで選ぶと、前に出ていたアプリに貼る。
@MainActor
final class SnippetMenu: NSObject {
    private let services: AppServices
    private let panel: PanelController
    private let openEditor: () -> Void
    private var chosen: Snippet?

    init(services: AppServices, panel: PanelController, openEditor: @escaping () -> Void) {
        self.services = services
        self.panel = panel
        self.openEditor = openEditor
    }

    func show(folderUUID: String) {
        guard let folder = (try? services.snippets.folders())?.first(where: { $0.uuid == folderUUID }), let folderID = folder.id else {
            NSSound.beep()
            return
        }
        if panel.isVisible { panel.close() }
        let front = NSWorkspace.shared.frontmostApplication
        let target = front?.bundleIdentifier == Bundle.main.bundleIdentifier ? nil : front
        let snippets = (try? services.snippets.snippets(folderId: folderID)) ?? []

        let menu = NSMenu(title: folder.name)
        menu.autoenablesItems = false
        let header = NSMenuItem(title: folder.name, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        if snippets.isEmpty {
            let empty = NSMenuItem(title: String(localized: "（スニペットがありません）"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for (i, s) in snippets.enumerated() {
            let title = s.displayTitle.isEmpty ? String(localized: "（題名なし）") : s.displayTitle
            let item = NSMenuItem(title: "\(i + 1). \(title)", action: #selector(pick(_:)), keyEquivalent: i < 9 ? "\(i + 1)" : "")
            item.keyEquivalentModifierMask = []
            item.target = self
            item.representedObject = s
            let symbol = s.kind == .image ? "photo" : (Template.isTemplate(s.text) ? "curlybraces" : "doc.text")
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            if s.kind == .text { item.toolTip = String(s.text.prefix(300)) }
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let edit = NSMenuItem(title: String(localized: "スニペットを編集…"), action: #selector(editSnippets), keyEquivalent: "")
        edit.target = self
        menu.addItem(edit)

        chosen = nil
        // 一覧を閉じるまでここで待つ。閉じたあとに、選んだものを貼る。
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        if let s = chosen {
            chosen = nil
            panel.pasteSnippet(s, to: target)
        }
    }

    @objc private func pick(_ item: NSMenuItem) {
        chosen = item.representedObject as? Snippet
    }

    @objc private func editSnippets() {
        DispatchQueue.main.async { self.openEditor() }
    }
}
