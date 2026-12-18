import AppKit
import SwiftUI
import ClipKeeperCore

/// スニペットの編集画面の窓（いつも 1 つ）。メニューバーと設定画面から開く。
@MainActor
final class SnippetEditorWindowController: NSWindowController, NSWindowDelegate {
    private let model: SnippetEditorModel

    init(store: SnippetStore, settingsStore: SettingsStore) {
        model = SnippetEditorModel(store: store, settingsStore: settingsStore)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 580),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = String(localized: "スニペットの編集")
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: SnippetEditorView(model: model))
        window.setFrameAutosaveName("ClipKeeperSnippetEditor")
        if !window.setFrameUsingName("ClipKeeperSnippetEditor") { window.center() }
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { nil }

    func show() {
        model.reload()
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        model.saveNow()
    }

    func windowDidResignKey(_ notification: Notification) {
        model.saveNow()
    }
}
