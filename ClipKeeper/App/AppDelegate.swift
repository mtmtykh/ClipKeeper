import AppKit
import Combine
import ServiceManagement
import ClipKeeperCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var services: AppServices!
    private var panel: PanelController!
    private(set) var holdSelect: HoldSelectController!
    private var statusItem: NSStatusItem?
    private var settingsWindow: SettingsWindowController?
    private var snippetEditor: SnippetEditorWindowController?
    private lazy var snippetMenu = SnippetMenu(services: services, panel: panel,
                                               openEditor: { [weak self] in self?.showSnippetEditor() })
    private var cancellables: Set<AnyCancellable> = []
    private var applied: AppSettings?
    private var benchmark: BenchmarkRunner?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            services = try AppServices()
        } catch {
            AppLog.error("起動に失敗: \(error)")
            let alert = NSAlert()
            alert.messageText = String(localized: "履歴のデータベースを開けませんでした")
            alert.informativeText = "\(error.localizedDescription)\n\(AppPaths.database.path)"
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        let services: AppServices = services
        AppLog.info("起動しました（版 \(Bundle.main.appVersion)、保存場所 \(AppPaths.dataDirectory.path)）")

        panel = PanelController(services: services)
        holdSelect = HoldSelectController(panel: panel)
        panel.onClose = { [weak self] in self?.holdSelect.reset() }
        holdSelect.onStateChange = { [weak self] in
            self?.registerHotKeys()
            self?.updatePermissionState()
        }
        services.onHistoryChanged = { [weak self] in self?.panel.refreshIfVisible() }
        services.monitor.onRecorded = { [weak self] in
            self?.panel.refreshIfVisible()
            services.ocr.kick()
            services.urlMeta.kick()
        }
        setUpMainMenu()

        services.settingsStore.$settings
            .sink { [weak self] settings in self?.apply(settings) }
            .store(in: &cancellables)

        services.snippets.onChange = {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .snippetsDidChange, object: nil)
                services.snippetSync.localDidChange()
            }
        }
        NotificationCenter.default.addObserver(forName: .snippetsDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.panel.isVisible, self.panel.model.tab == .snippets else { return }
                self.panel.model.reloadFolders()
                self.panel.model.reloadSnippets()
            }
        }

        services.startMaintenance()
        checkPermissionsAtLaunch()
        if !LaunchOptions.isBenchmark {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                services.ocr.kick()
                services.urlMeta.kick()
            }
        }

        if let benchmarkOutput = LaunchOptions.benchmarkOutput {
            benchmark = BenchmarkRunner(panel: panel, output: URL(fileURLWithPath: benchmarkOutput))
            benchmark?.start()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        services?.settingsStore.saveNow()
    }

    /// Finder などからもう一度開いたときは設定を出す（メニューバーのしるしを消していても戻れるように）。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    // MARK: - 設定の反映（再起動なしですぐ効く）

    private func apply(_ settings: AppSettings) {
        let old = applied
        applied = settings

        if old?.general.pollingInterval != settings.general.pollingInterval, !LaunchOptions.isBenchmark {
            services.monitor.start(interval: settings.general.pollingInterval)
        }
        if old?.keyBindings != settings.keyBindings || old?.editor != settings.editor {
            holdSelect.configure(settings)
            updatePermissionState()
            registerHotKeys()
        }
        if old?.general.showMenuBarIcon != settings.general.showMenuBarIcon {
            updateStatusItem(visible: settings.general.showMenuBarIcon)
        }
        if old?.general.showDockIcon != settings.general.showDockIcon {
            NSApp.setActivationPolicy(settings.general.showDockIcon ? .regular : .accessory)
        }
        if old?.general.appearance != settings.general.appearance {
            switch settings.general.appearance {
            case .system: NSApp.appearance = nil
            case .light: NSApp.appearance = NSAppearance(named: .aqua)
            case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
            }
        }
        if old != nil, old?.general.launchAtLogin != settings.general.launchAtLogin {
            LoginItem.set(enabled: settings.general.launchAtLogin)
        }
        if old != nil, old?.history != settings.history {
            services.prune()
        }
        if old?.history.temporaryMode != settings.history.temporaryMode {
            if old != nil && !settings.history.temporaryMode {
                // オフにしたら一時履歴を消して元に戻す。
                do { try services.store.deleteTemporary() } catch { AppLog.error("一時履歴の消去に失敗: \(error)") }
                AppLog.info("一時履歴モードをオフにし、一時履歴を消しました")
            } else if settings.history.temporaryMode {
                AppLog.info("一時履歴モードをオンにしました")
            }
            updateStatusIcon()
            panel.refreshIfVisible()
        }
        if old != nil, old?.url != settings.url, settings.url.fetchMetadata {
            services.urlMeta.kick()
        }
        if old != nil, old?.ocr != settings.ocr, settings.ocr.enabled {
            services.ocr.kick()
        }
        if old?.snippets.iCloudSync != settings.snippets.iCloudSync {
            services.snippetSync.setEnabled(settings.snippets.iCloudSync)
        }
        if old?.general.showDetailPane != settings.general.showDetailPane, old != nil {
            panel.refreshIfVisible()
        }
    }

    /// キーの記録中に、全体のキーを外す。
    func unregisterHotKeys() {
        services?.hotKeys.unregisterAll()
    }

    func registerHotKeys() {
        guard !HotKeyRecordingState.isRecording else { return }
        let bindings = services.settings.keyBindings
        var actions: [ActionID: () -> Void] = [:]
        // 押したまま選ぶ操作が動いていて、同じキーなら、パネルを開くのもそちらに任せる。
        let handledByHold = holdSelect.isRunning && bindings[.openPanel] == bindings[.holdSelect]
        if !handledByHold {
            actions[.openPanel] = { [weak self] in self?.openPanelFromHotKey() }
        }
        actions[.openSnippets] = { [weak self] in
            guard let self else { return }
            if self.panel.isVisible { self.panel.close() } else { self.panel.show(tab: .snippets) }
        }
        actions[.toggleTemporaryMode] = { [weak self] in self?.toggleTemporaryMode() }
        actions[.captureScreenText] = { [services] in services?.screenText.start() }
        actions[.captureFormula] = { [services] in services?.screenText.start(forced: .formula) }
        actions[.colorPicker] = { [services] in if let services { ColorPickerService.pick(services: services) } }
        // スニペットのフォルダを開くキー（Clipy のように、そのフォルダの一覧をカーソルの位置に出す）
        var folders: [String: () -> Void] = [:]
        for (uuid, _) in bindings.snippetFolderShortcuts {
            folders[uuid] = { [weak self] in self?.snippetMenu.show(folderUUID: uuid) }
        }
        services.hotKeys.apply(bindings, actions: actions, folders: folders)
        // 修飾キーだけの2回押し（⌥ ×2 など）は Carbon では登録できないので、入力監視の見張りで受ける
        var taps: [Modifiers: () -> Void] = [:]
        for (action, handler) in actions {
            if let s = bindings[action], s.isModifierDoubleTap { taps[s.modifiers] = handler }
        }
        for (uuid, s) in bindings.snippetFolderShortcuts where s.isModifierDoubleTap {
            if let handler = folders[uuid] { taps[s.modifiers] = handler }
        }
        holdSelect.setModifierTaps(taps)
        NotificationCenter.default.post(name: .hotKeysDidChange, object: nil)
    }

    private func openPanelFromHotKey() {
        panel.toggle()
        // 押したまま選ぶ操作が許可待ちで止まっていれば、一度だけ理由を知らせる。
        if services.settings.keyBindings[.holdSelect] != nil, !holdSelect.isRunning,
           LocalRecords().firstTime(.didExplainInputMonitoring) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.panel.close()
                PermissionPrompter.explain(.inputMonitoring)
            }
        }
    }

    // MARK: - メニューバー

    private func updateStatusItem(visible: Bool) {
        if !visible {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        let warn = NSMenuItem(title: String(localized: "入力監視が未許可: ⌘⇧ を離しても貼りません…"),
                              action: #selector(explainInputMonitoringFromMenu), keyEquivalent: "")
        warn.target = self
        warn.tag = Self.permissionMenuTag
        warn.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(paletteColors: [.systemOrange]))
        menu.addItem(warn)
        menu.addItem(withTitle: String(localized: "履歴を開く"), action: #selector(openPanelFromMenu), keyEquivalent: "").target = self
        menu.addItem(withTitle: String(localized: "スニペットを開く"), action: #selector(openSnippetsFromMenu), keyEquivalent: "").target = self
        menu.addItem(withTitle: String(localized: "スニペットを編集…"), action: #selector(openSnippetEditorFromMenu), keyEquivalent: "").target = self
        menu.addItem(.separator())
        let temp = NSMenuItem(title: String(localized: "一時履歴モード"), action: #selector(toggleTemporaryModeFromMenu), keyEquivalent: "")
        temp.target = self
        temp.tag = Self.temporaryMenuTag
        menu.addItem(temp)
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "設定…"), action: #selector(openSettingsFromMenu), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "ClipKeeper を終了"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
        updateStatusIcon()
    }

    private static let temporaryMenuTag = 77
    private static let permissionMenuTag = 78
    /// 起動のあと、許可待ちだったか（許可が出た瞬間を知らせるため）
    private var holdWasWaiting = false

    /// 入力監視の許可の状態を、メニューバーのしるし、メニュー、パネルの帯に反映する。
    func updatePermissionState() {
        let waiting = holdSelect.isWaitingForPermission
        if holdWasWaiting && !waiting && holdSelect.isRunning {
            Toast.show(String(localized: "入力監視が許可されました。押したまま選んで貼る操作が使えます"), kind: .success)
        }
        holdWasWaiting = waiting
        panel.model.holdNeedsPermission = waiting
        updateStatusIcon()
    }

    @objc private func explainInputMonitoringFromMenu() {
        PermissionPrompter.explain(.inputMonitoring, force: true)
    }

    /// 一時履歴モードの間は、しるしを変えて分かるようにする。
    private func updateStatusIcon() {
        let on = services.settings.history.temporaryMode
        let waiting = holdSelect?.isWaitingForPermission ?? false
        var image = NSImage(systemSymbolName: on ? "eye.slash.circle.fill" : "list.clipboard",
                            accessibilityDescription: on ? String(localized: "ClipKeeper（一時履歴モード）") : "ClipKeeper")
        if waiting, let base = image { image = Self.withWarningDot(base) }
        statusItem?.button?.image = image
        if let warn = statusItem?.menu?.item(withTag: Self.permissionMenuTag) {
            warn.isHidden = !waiting
        }
        statusItem?.button?.contentTintColor = on ? .systemOrange : nil
        statusItem?.menu?.item(withTag: Self.temporaryMenuTag)?.state = on ? .on : .off
    }

    /// しるしの右上にオレンジの点を付ける（許可待ちの目印）。明るい表示と暗い表示の両方で見えるよう、毎回描く。
    private static func withWarningDot(_ base: NSImage) -> NSImage {
        let size = base.size
        let image = NSImage(size: size, flipped: false) { rect in
            let tinted = base.copy() as! NSImage
            tinted.isTemplate = false
            NSColor.labelColor.set()
            tinted.draw(in: rect)
            rect.fill(using: .sourceIn)
            let d = size.height * 0.42
            let dot = NSRect(x: rect.maxX - d, y: rect.maxY - d, width: d, height: d)
            NSColor.systemOrange.setFill()
            NSBezierPath(ovalIn: dot).fill()
            return true
        }
        image.accessibilityDescription = String(localized: "ClipKeeper（入力監視が未許可）")
        return image
    }

    func toggleTemporaryMode() {
        services.settingsStore.settings.history.temporaryMode.toggle()
    }

    @objc private func toggleTemporaryModeFromMenu() {
        toggleTemporaryMode()
    }

    @objc private func openSnippetsFromMenu() {
        DispatchQueue.main.async { self.panel.show(tab: .snippets) }
    }

    @objc private func openPanelFromMenu() {
        DispatchQueue.main.async { self.panel.show() }
    }

    @objc private func openSettingsFromMenu() {
        showSettings()
    }

    @objc private func openSnippetEditorFromMenu() {
        showSnippetEditor()
    }

    /// スニペットの編集画面を出す（いつも 1 つ）。
    func showSnippetEditor() {
        if snippetEditor == nil {
            snippetEditor = SnippetEditorWindowController(store: services.snippets, settingsStore: services.settingsStore)
        }
        snippetEditor?.show()
    }

    func showSettings() {
        if settingsWindow == nil { settingsWindow = SettingsWindowController(services: services) }
        settingsWindow?.show()
    }

    /// ⌘, や ⌘C などを設定画面で使えるように、アプリのメニューを用意する。
    private func setUpMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: String(localized: "設定…"), action: #selector(openSettingsFromMenu), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "ClipKeeper を終了"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: String(localized: "編集"))
        edit.addItem(withTitle: String(localized: "取り消す"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: String(localized: "やり直す"), action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: String(localized: "カット"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: String(localized: "コピー"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: String(localized: "ペースト"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: String(localized: "すべてを選択"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: String(localized: "ウインドウ"))
        window.addItem(withTitle: String(localized: "閉じる"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = window
        main.addItem(windowItem)
        NSApp.mainMenu = main
    }

    // MARK: - 権限

    private func checkPermissionsAtLaunch() {
        for kind in PermissionKind.allCases {
            AppLog.info("権限 \(kind.rawValue): \(Permissions.isGranted(kind) ? "許可済み" : "未許可")")
        }
        // 押したまま選ぶ操作のため、入力監視の許可を求める（システム設定の一覧に載る）。
        if services.settings.keyBindings[.holdSelect] != nil || services.settings.editor.quickEditEnabled,
           !Permissions.isGranted(.inputMonitoring),
           !LaunchOptions.isBenchmark {
            Permissions.request(.inputMonitoring)
        }
        if !Permissions.isGranted(.accessibility), !LaunchOptions.isBenchmark,
           LocalRecords().firstTime(.didExplainAccessibility) {
            PermissionPrompter.explain(.accessibility)
        }
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        updateStatusIcon()
    }
}

extension Notification.Name {
    static let hotKeysDidChange = Notification.Name("ClipKeeper.hotKeysDidChange")
}

extension Bundle {
    var appVersion: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }
}

/// ログイン時の起動（SMAppService）。
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func set(enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            AppLog.error("ログイン項目の変更に失敗: \(error)")
        }
    }
}

/// キーの記録中は全体のキーを外しておく（記録したいキーが横取りされないように）。
@MainActor
enum HotKeyRecordingState {
    static var isRecording = false {
        didSet {
            guard isRecording != oldValue else { return }
            if isRecording {
                (NSApp.delegate as? AppDelegate)?.unregisterHotKeys()
            } else {
                (NSApp.delegate as? AppDelegate)?.registerHotKeys()
            }
        }
    }
}
