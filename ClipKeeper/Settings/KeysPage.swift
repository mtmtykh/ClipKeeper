import SwiftUI
import ClipKeeperCore

extension ActionID {
    var title: String {
        switch self {
        case .openPanel: return String(localized: "パネルを開く")
        case .holdSelect: return String(localized: "押したまま選んで貼る")
        case .holdSelectReverse: return String(localized: "押したまま選ぶ（逆向き）")
        case .captureScreenText: return String(localized: "画面の文字をコピー")
        case .colorPicker: return String(localized: "色のスポイト")
        case .quickEdit: return String(localized: "すぐ編集")
        case .toggleTemporaryMode: return String(localized: "一時履歴モードの切り替え")
        case .openSnippets: return String(localized: "スニペットを開く")
        case .paste: return String(localized: "貼り付け")
        case .pastePlain: return String(localized: "書式なしで貼り付け")
        case .pin: return String(localized: "ピン留め")
        case .edit: return String(localized: "編集")
        case .openURL: return String(localized: "URL を開く")
        case .filterKind: return String(localized: "種類で絞り込む")
        case .expand: return String(localized: "大きく表示")
        case .deleteItem: return String(localized: "項目を消す")
        case .saveSnippet: return String(localized: "スニペットに登録")
        case .pasteNth: return String(localized: "上から n 番目を貼る")
        case .nextTab: return String(localized: "次のタブ")
        case .previousTab: return String(localized: "前のタブ")
        case .nextFolder: return String(localized: "次のフォルダ")
        case .previousFolder: return String(localized: "前のフォルダ")
        case .captureFormula: return String(localized: "画面の数式をコピー")
        case .pasteLaTeX: return String(localized: "LaTeX にして貼る")
        case .pasteUnicode: return String(localized: "記号の文字（κ、σ² など）にして貼る")
        case .pasteBibTeX: return String(localized: "BibTeX を整えて貼る")
        case .pastePDFRepaired: return String(localized: "PDF の改行を直して貼る")
        case .pasteRaw: return String(localized: "変換前の文を貼る")
        case .pastePunctuation: return String(localized: "句読点をそろえて貼る")
        case .pasteUnits: return String(localized: "数値と単位をそろえて貼る")
        case .pasteCite: return String(localized: "\\cite{…} にして貼る")
        case .pasteMarkdownLink: return String(localized: "URL を Markdown のリンクで貼る")
        case .pasteImageText: return String(localized: "画像の中の文字を貼る")
        case .pasteBibFromDOI: return String(localized: "DOI・arXiv から BibTeX を貼る")
        }
    }

    /// 何段階目で動くようになるか。nil は今動く。
    var availableFromStage: Int? {
        switch self {
        case .openPanel, .paste, .pasteNth, .deleteItem,
             .holdSelect, .holdSelectReverse, .pastePlain, .pin, .filterKind, .expand,
             .toggleTemporaryMode, .openSnippets, .saveSnippet, .nextTab, .previousTab, .nextFolder, .previousFolder,
             .captureScreenText, .quickEdit, .colorPicker, .edit, .openURL,
             .captureFormula, .pasteLaTeX, .pasteUnicode, .pasteBibTeX, .pastePDFRepaired, .pasteRaw, .pastePunctuation, .pasteUnits, .pasteCite,
             .pasteMarkdownLink, .pasteImageText, .pasteBibFromDOI:
            return nil
        }
    }

    var note: String? {
        switch self {
        case .pasteNth: return String(localized: "数字キーを押して記録します（初期値は ⌘1〜⌘9。数字だけで検索できるように）。修飾キーなしにした場合は、検索欄が空のときだけ貼り付けに使います。")
        case .holdSelect: return String(localized: "修飾キーを押したまま、進めるキーを押すたびに1つ下へ進み、離すと選んでいる項目を貼ります（1回だけなら1つ目）。貼らずにパネルを開いておくには、押したまま Space を押します。途中で Esc を押すと何もせずに閉じます。途中で下の「押したまま選ぶ途中のキー」を押すと、その形ですぐ貼ります。")
        case .holdSelectReverse: return String(localized: "上の修飾キーを押したまま押すと、1つ上へ戻ります。")
        case .expand: return String(localized: "修飾キーなしのキーは、検索欄が空のときだけ使います。")
        case .filterKind: return String(localized: "押したあと、下の「種類のキー」で種類を選びます。")
        case .quickEdit: return String(localized: "記録したキーを続けて2回押すと開きます。")
        case .deleteItem: return String(localized: "検索欄で文字を消す操作と区別するため、修飾キーが必要です。")
        default: return nil
        }
    }
}

extension CommonKeyUse {
    var message: String {
        switch self {
        case .screenshot: return String(localized: "macOS の画面撮影（⌘⇧3〜6）と重なります。")
        case .spotlight: return String(localized: "Spotlight（⌘Space）と重なります。")
        case .inputSource: return String(localized: "入力ソースの切り替えと重なる可能性があります。")
        case .appSwitcher: return String(localized: "アプリの切り替え（⌘Tab）と重なります。")
        case .standardEdit: return String(localized: "コピーや貼り付けなどの標準のキーと重なります。")
        case .appCommand: return String(localized: "多くのアプリが使うキー（保存・閉じる・終了など）と重なります。")
        case .pasteAndMatchStyle: return String(localized: "多くのアプリの「スタイルを合わせて貼り付け」と重なる可能性があります。")
        case .forceQuit: return String(localized: "「強制終了」と重なります。")
        case .lockScreen: return String(localized: "画面のロックと重なります。")
        }
    }
}

struct KeysPage: View {
    @ObservedObject var store: SettingsStore
    @State private var pending: PendingChange?
    @State private var rejection: String?
    @Environment(\.appServices) private var services
    @State private var failed: Set<ActionID> = []
    @State private var holdRunning = (NSApp.delegate as? AppDelegate)?.holdSelect?.isRunning ?? false

    /// 重なりがあったときに、選ばせてから行う変更。
    struct PendingChange: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        let apply: (inout AppSettings) -> Void
    }

    var body: some View {
        Form {
            Section {
                ForEach(ActionID.allCases.filter { $0.scope == .global }, id: \.self, content: row)
                Toggle(isOn: $store.settings.general.holdSelectBothShiftsReverse) {
                    Text("押したまま選ぶとき、もう片方の ⇧ も押すと上へ戻る")
                    Text("たとえば左の ⌘⇧ を押したまま V で下へ進み、右の ⇧ も足して V を押すと 1 つ上へ戻ります。修飾キーに ⇧ が入っているときだけ効きます。")
                }
                .disabled(!(store.settings.keyBindings[.holdSelect]?.modifiers.contains(.shift) ?? false))
                Toggle(isOn: $store.settings.general.holdSelectReleasePastes) {
                    Text("離したとき、選んでいる項目をいつも貼る")
                    Text("1 回だけ押して離したときも、1 つ目を貼ります。貼らずにパネルを開いておくには、押したまま「パネルを開いたまま」のキー（初期値は Space）を押します。オフにすると、1 回だけ押して離したときはパネルが開いたままになります。")
                }
            } header: {
                Text("全体で効くキー")
            } footer: {
                Text("ほかのアプリを使っている間も効きます。").settingsNote().foregroundStyle(.secondary)
            }
            Section("パネルの中だけで効くキー") {
                ForEach(ActionID.allCases.filter { $0.scope == .panel }, id: \.self, content: row)
            }
            Section {
                ForEach(store.settings.kindFilterKeys.entries, id: \.keyCode) { entry in
                    HStack {
                        if let kind = entry.kind {
                            Label(kind.title, systemImage: kind.symbolName)
                        } else {
                            Label("すべて", systemImage: "square.grid.2x2")
                        }
                        Spacer()
                        ShortcutRecorder(display: KeyCodes.name(for: entry.keyCode), keyOnly: true) { recorded in
                            assignKindKey(recorded.keyCode, to: entry.kind)
                        }
                    }
                }
            } header: {
                Text("種類のキー")
            } footer: {
                Text("「種類で絞り込む」のあとに押すキーです。修飾キーは使いません。").settingsNote().foregroundStyle(.secondary)
            }
            Section {
                ForEach(store.settings.holdActionKeys.entries, id: \.keyCode) { entry in
                    HStack {
                        Text(entry.action.title)
                        Spacer()
                        ShortcutRecorder(display: KeyCodes.name(for: entry.keyCode), keyOnly: true) { recorded in
                            assignHoldKey(recorded.keyCode, to: entry.action)
                        }
                    }
                }
                HStack {
                    Text("貼らずにパネルを開いたまま")
                    Spacer()
                    ShortcutRecorder(display: KeyCodes.name(for: store.settings.holdActionKeys.keepOpen), keyOnly: true) { recorded in
                        assignHoldKey(recorded.keyCode, to: nil)
                    }
                }
            } header: {
                Text("押したまま選ぶ途中のキー")
            } footer: {
                Text("⌘⇧ を押したまま V で選び、このキーを押すと、その形ですぐ貼ります。左手で ⌘⇧ を押したまま右手で押せるよう、初期値は右手側のキーにしています。押したまま選んでいる間だけ効くので、ほかのアプリの ⌘⇧ のキーとはぶつかりません。").settingsNote().foregroundStyle(.secondary)
            }
            if let rejection {
                Text(rejection).foregroundStyle(.orange)
            }
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("キー早見表")
                        Text("今の割り当てで、すべてのキー操作を A4 1 枚の PDF にまとめます。").settingsNote().foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        CheatSheetExporter.exportWithPanel(settings: store.settings, snippets: services?.snippets)
                    } label: {
                        Label("PDF で書き出す…", systemImage: "doc.richtext")
                    }
                }
            }
            ResetPageButton {
                store.settings.keyBindings = .defaults
                store.settings.kindFilterKeys = KindFilterKeys()
                store.settings.holdActionKeys = HoldActionKeys()
            }
        }
        .alert(item: $pending) { p in
            Alert(title: Text("キーの割り当てが重なっています"), message: Text(p.message),
                  primaryButton: .destructive(Text(p.title)) { p.apply(&store.settings) },
                  secondaryButton: .cancel(Text("元のままにする")))
        }
        .onAppear { failed = services?.hotKeys.failedActions ?? [] }
        .onReceive(NotificationCenter.default.publisher(for: .hotKeysDidChange)) { _ in
            failed = services?.hotKeys.failedActions ?? []
            holdRunning = (NSApp.delegate as? AppDelegate)?.holdSelect?.isRunning ?? false
        }
    }

    private var bindings: KeyBindings { store.settings.keyBindings }

    @ViewBuilder
    private func row(_ action: ActionID) -> some View {
        let shortcut = bindings.effective(action)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(action.title)
                if let stage = action.availableFromStage {
                    Text("第\(stage)段階で有効").settingsNote().foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(.quaternary))
                }
                Spacer()
                switch action {
                case .holdSelect:
                    ModifierToggles(modifiers: bindings[.holdSelect]?.modifiers ?? []) { setHoldModifiers($0) }
                        .disabled(bindings[.holdSelect] == nil)
                    Text("＋").foregroundStyle(.secondary)
                    ShortcutRecorder(display: bindings[.holdSelect].map { KeyCodes.name(for: $0.keyCode) }, keyOnly: true) { recorded in
                        let mods = bindings[.holdSelect]?.modifiers ?? ActionID.holdSelect.defaultShortcut!.modifiers
                        assign(Shortcut(keyCode: recorded.keyCode, modifiers: mods), to: action)
                    }
                case .holdSelectReverse:
                    Text(bindings[.holdSelect]?.modifiers.symbols ?? "").foregroundStyle(.secondary)
                    Text("＋").foregroundStyle(.secondary)
                    ShortcutRecorder(display: bindings[.holdSelectReverse].map { KeyCodes.name(for: $0.keyCode) }, keyOnly: true) { recorded in
                        assign(Shortcut(keyCode: recorded.keyCode, modifiers: bindings[.holdSelect]?.modifiers ?? []), to: action)
                    }
                    .disabled(bindings[.holdSelect] == nil)
                default:
                    ShortcutRecorder(display: shortcut?.displayString, digitsOnly: action == .pasteNth,
                                     allowsModifierDoubleTap: action.scope == .global && action != .quickEdit) { recorded in
                        assign(recorded, to: action)
                    }
                }
                Button {
                    var b = bindings
                    b[action] = nil
                    store.settings.keyBindings = b
                } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("割り当てを外す")
                    .disabled(bindings[action] == nil)
                Button {
                    restoreDefault(action)
                } label: { Image(systemName: "arrow.uturn.backward.circle") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("初期値に戻す")
                    .disabled(bindings[action] == action.defaultShortcut)
            }
            if let note = action.note {
                Text(note).settingsNote().foregroundStyle(.secondary)
            }
            if action.scope == .global, let shortcut, let use = KeyBindings.commonUse(of: shortcut) {
                Label(use.message, systemImage: "exclamationmark.triangle").settingsNote().foregroundStyle(.orange)
            }
            if failed.contains(action) {
                Label("ほかのアプリが使っているため登録できませんでした。", systemImage: "xmark.octagon")
                    .settingsNote().foregroundStyle(.red)
            }
            if action == .holdSelect, bindings[.holdSelect] != nil, !holdRunning {
                Label("入力監視の許可がないため止まっています（「権限」のページで許可できます）。パネルを開く操作は使えます。",
                      systemImage: "exclamationmark.triangle")
                    .settingsNote().foregroundStyle(.orange)
            }
        }
    }

    private func restoreDefault(_ action: ActionID) {
        guard let def = action.defaultShortcut else {
            var b = bindings
            b[action] = nil
            store.settings.keyBindings = b
            return
        }
        assign(def, to: action)
    }

    private func assign(_ recorded: Shortcut, to action: ActionID) {
        rejection = nil
        var shortcut = recorded
        if action == .quickEdit { shortcut.doublePress = true }
        if action.scope == .global, shortcut.modifiers.isEmpty, !KeyCodes.functionKeys.contains(shortcut.keyCode) {
            rejection = String(localized: "全体で効くキーには、⌘ ⌥ ⌃ ⇧ のどれかを含めてください（F キーを除く）。")
            return
        }
        if action == .deleteItem, shortcut.modifiers.isEmpty {
            rejection = String(localized: "「項目を消す」には修飾キーを含めてください。")
            return
        }
        let others = bindings.conflicts(assigning: shortcut, to: action)
        // スニペットのフォルダを開くキーとの重なりも見る
        let folderUUIDs = bindings.folderConflicts(assigning: shortcut, to: action)
        let folderNames = folderUUIDs.map { uuid in
            String(localized: "フォルダ「\((try? services?.snippets.folders())??.first { $0.uuid == uuid }?.name ?? "?")」")
        }
        if others.isEmpty && folderUUIDs.isEmpty {
            var b = bindings
            b[action] = shortcut
            store.settings.keyBindings = b
        } else {
            pending = PendingChange(
                title: String(localized: "「\(action.title)」に割り当てる"),
                message: String(localized: "\(shortcut.displayString) は「\((others.map(\.title) + folderNames).joined(separator: "」「"))」にも割り当てられています。どちらを残しますか？"),
                apply: { settings in
                    for other in others { settings.keyBindings[other] = nil }
                    for uuid in folderUUIDs { settings.keyBindings.setSnippetFolderShortcut(nil, uuid: uuid) }
                    settings.keyBindings[action] = shortcut
                })
        }
    }

    private func setHoldModifiers(_ modifiers: Modifiers) {
        rejection = nil
        guard !modifiers.isEmpty else {
            rejection = String(localized: "押したまま選ぶ操作には、修飾キーが1つ以上必要です。")
            return
        }
        var trial = bindings
        trial.setHoldModifiers(modifiers)
        let others = trial.conflicts()
            .filter { [.holdSelect, .holdSelectReverse].contains($0.first) || [.holdSelect, .holdSelectReverse].contains($0.second) }
            .flatMap { [$0.first, $0.second] }
            .filter { $0 != .holdSelect && $0 != .holdSelectReverse }
        if others.isEmpty {
            store.settings.keyBindings = trial
        } else {
            pending = PendingChange(
                title: String(localized: "「\(ActionID.holdSelect.title)」を変える"),
                message: String(localized: "\(modifiers.symbols) にすると「\(others.map(\.title).joined(separator: "」「"))」と重なります。どちらを残しますか？"),
                apply: { settings in
                    settings.keyBindings.setHoldModifiers(modifiers)
                    for other in others { settings.keyBindings[other] = nil }
                })
        }
    }

    /// action が nil なら「貼らずにパネルを開いたまま」のキー。
    private func assignHoldKey(_ keyCode: Int, to action: ActionID?) {
        rejection = nil
        let bindings = store.settings.keyBindings
        if HoldActionKeys.isReserved(keyCode, advance: bindings[.holdSelect]?.keyCode, reverse: bindings.effective(.holdSelectReverse)?.keyCode) {
            rejection = String(localized: "\(KeyCodes.name(for: keyCode)) は押したまま選ぶ操作で使うので、割り当てられません")
            return
        }
        var keys = store.settings.holdActionKeys
        let keepTitle = String(localized: "貼らずにパネルを開いたまま")
        let previous = action.map { a in keys.entries.first { $0.action == a }!.keyCode } ?? keys.keepOpen
        func setKey(_ k: Int, _ a: ActionID?, in s: inout HoldActionKeys) {
            if let a { s.set(k, for: a) } else { s.keepOpen = k }
        }
        // 重なる相手（貼り方の 6 つか、開いたままのキー）
        let clash: (action: ActionID?, title: String)?
        if let hit = keys.entries.first(where: { $0.keyCode == keyCode && $0.action != action }) {
            clash = (hit.action, hit.action.title)
        } else if action != nil && keys.keepOpen == keyCode {
            clash = (nil, keepTitle)
        } else {
            clash = nil
        }
        guard let clash else {
            setKey(keyCode, action, in: &keys)
            store.settings.holdActionKeys = keys
            return
        }
        pending = PendingChange(
            title: String(localized: "入れ替える"),
            message: String(localized: "\(KeyCodes.name(for: keyCode)) は「\(clash.title)」に使われています。「\(clash.title)」を \(KeyCodes.name(for: previous)) にして入れ替えますか？"),
            apply: { settings in
                setKey(previous, clash.action, in: &settings.holdActionKeys)
                setKey(keyCode, action, in: &settings.holdActionKeys)
            })
    }

    private func assignKindKey(_ keyCode: Int, to kind: ClipKind?) {
        rejection = nil
        var keys = store.settings.kindFilterKeys
        let previous = keys.entries.first { $0.kind == kind }!.keyCode
        guard let clash = keys.entries.first(where: { $0.keyCode == keyCode && $0.kind != kind }) else {
            keys.set(keyCode, for: kind)
            store.settings.kindFilterKeys = keys
            return
        }
        let clashName = clash.kind?.title ?? String(localized: "すべて")
        pending = PendingChange(
            title: String(localized: "入れ替える"),
            message: String(localized: "\(KeyCodes.name(for: keyCode)) は「\(clashName)」に使われています。「\(clashName)」を \(KeyCodes.name(for: previous)) にして入れ替えますか？"),
            apply: { settings in
                settings.kindFilterKeys.set(previous, for: clash.kind)
                settings.kindFilterKeys.set(keyCode, for: kind)
            })
    }
}

/// ⌃⌥⇧⌘ を1つずつ切り替える。
struct ModifierToggles: View {
    let modifiers: Modifiers
    let onChange: (Modifiers) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach([(Modifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")], id: \.1) { flag, symbol in
                Toggle(symbol, isOn: Binding(
                    get: { modifiers.contains(flag) },
                    set: { on in
                        var m = modifiers
                        if on { m.insert(flag) } else { m.remove(flag) }
                        onChange(m)
                    }))
                .toggleStyle(.button)
            }
        }
    }
}

/// 押すと記録が始まり、実際に押したキーを記録する欄。
struct ShortcutRecorder: View {
    let display: String?
    var keyOnly = false
    var digitsOnly = false
    /// 修飾キーだけの2回押し（⌥ ×2 など）も受け付ける。
    var allowsModifierDoubleTap = false
    let onRecord: (Shortcut) -> Void
    @State private var recording = false
    @State private var monitor: Any?
    @State private var flagsMonitor: Any?

    var body: some View {
        Button {
            recording ? stop() : start()
        } label: {
            Text(recording ? String(localized: "キーを押してください…") : (display ?? String(localized: "なし")))
                .frame(minWidth: keyOnly ? 60 : 120)
                .foregroundStyle(recording ? Color.accentColor : (display == nil ? .secondary : .primary))
        }
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        HotKeyRecordingState.isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let modifiers = Modifiers(event.modifierFlags.intersection(.deviceIndependentFlagsMask))
            let keyCode = Int(event.keyCode)
            if keyCode == KeyCodes.escape && modifiers.isEmpty {
                stop()
                return nil
            }
            if digitsOnly {
                guard KeyCodes.digits[keyCode] != nil else { NSSound.beep(); return nil }
                onRecord(Shortcut(keyCode: Shortcut.digitsKeyCode, modifiers: modifiers))
            } else {
                onRecord(Shortcut(keyCode: keyCode, modifiers: keyOnly ? [] : modifiers))
            }
            stop()
            return nil
        }
        if allowsModifierDoubleTap {
            // 修飾キーだけを2回すばやく押したら、それを記録する
            var detector = ModifierTapDetector()
            flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                let modifiers = Modifiers(event.modifierFlags.intersection(.deviceIndependentFlagsMask))
                if let tapped = detector.flagsChanged(modifiers, at: event.timestamp) {
                    onRecord(.modifierDoubleTap(tapped))
                    stop()
                }
                return event
            }
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
        flagsMonitor = nil
        if recording {
            recording = false
            HotKeyRecordingState.isRecording = false
        }
    }
}
