import SwiftUI
import UniformTypeIdentifiers
import ClipKeeperCore

struct GeneralPage: View {
    @ObservedObject var store: SettingsStore
    @State private var loginStatus = ""
    @State private var confirmResetAll = false
    @State private var message: String?

    var body: some View {
        Form {
            Section("起動と表示") {
                Toggle("ログイン時に起動する", isOn: $store.settings.general.launchAtLogin)
                if LoginItem.needsApproval {
                    Text("システム設定の「一般 > ログイン項目」で許可が必要です。")
                        .settingsNote().foregroundStyle(.orange)
                }
                Toggle("メニューバーにアイコンを出す", isOn: $store.settings.general.showMenuBarIcon)
                if !store.settings.general.showMenuBarIcon {
                    Text("メニューバーのアイコンを消したあとは、Finder などから ClipKeeper をもう一度開くと設定が開きます。")
                        .settingsNote().foregroundStyle(.secondary)
                }
                Toggle("Dock にアイコンを出す", isOn: $store.settings.general.showDockIcon)
                Picker("表示", selection: $store.settings.general.appearance) {
                    Text("システムに合わせる").tag(AppearanceMode.system)
                    Text("明るい").tag(AppearanceMode.light)
                    Text("暗い").tag(AppearanceMode.dark)
                }
                Picker("設定画面の文字の大きさ", selection: $store.settings.general.settingsTextSize) {
                    Text("標準").tag(SettingsTextSize.standard)
                    Text("大きい").tag(SettingsTextSize.large)
                    Text("とても大きい").tag(SettingsTextSize.extraLarge)
                }
            }
            Section("パネル") {
                Picker("開く位置", selection: $store.settings.general.panelPosition) {
                    Text("カーソル位置").tag(PanelPosition.cursor)
                    Text("画面の中央").tag(PanelPosition.screenCenter)
                    Text("前回の位置").tag(PanelPosition.lastPosition)
                }
                Toggle("右側に詳しい表示を出す", isOn: $store.settings.general.showDetailPane)
            }
            Section("貼り付けと記録") {
                Toggle("貼り付けのあとにクリップボードを元に戻す", isOn: $store.settings.general.restoreClipboardAfterPaste)
                SeparatorPicker(separator: $store.settings.general.multiPasteSeparator)
                LabeledContent("履歴を調べる間隔") {
                    HStack {
                        Slider(value: $store.settings.general.pollingInterval, in: GeneralSettings.pollingRange, step: 0.05)
                            .frame(width: 200)
                        Text(String(format: String(localized: "%.2f 秒"), store.settings.general.pollingInterval))
                            .monospacedDigit().frame(width: 60, alignment: .trailing)
                    }
                }
            }
            Section("設定全体") {
                HStack {
                    Button("書き出す…", action: exportSettings)
                    Button("読み込む…", action: importSettings)
                    Spacer()
                    Button("すべての設定を初期値に戻す") { confirmResetAll = true }
                }
                if let message { Text(message).settingsNote().foregroundStyle(.secondary) }
            }
            ResetPageButton { store.settings.general = GeneralSettings() }
        }
        .confirmationDialog("すべての設定を初期値に戻しますか？", isPresented: $confirmResetAll) {
            Button("すべて初期値に戻す", role: .destructive) { store.settings = AppSettings() }
        } message: {
            Text("キーの割り当てと除外アプリも初期値に戻ります。履歴は消えません。")
        }
    }

    private func exportSettings() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "ClipKeeper-settings.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.exportSettings(to: url)
            message = String(localized: "書き出しました: \(url.lastPathComponent)")
        } catch {
            message = String(localized: "書き出せませんでした: \(error.localizedDescription)")
        }
    }

    private func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.importSettings(from: url)
            message = String(localized: "読み込みました")
        } catch {
            message = String(localized: "読み込めませんでした（形式が違うか、新しいバージョンの設定です）")
        }
    }
}

/// まとめて貼るときの区切り。
struct SeparatorPicker: View {
    @Binding var separator: String

    static let presets: [(String, LocalizedStringKey)] = [
        ("\n", "改行"), ("\n\n", "空行"), (" ", "空白"), ("\t", "タブ"), (", ", "カンマ"), ("", "なし"),
    ]
    private static let custom = "\u{0}custom"

    var body: some View {
        let isPreset = Self.presets.contains { $0.0 == separator }
        Picker("まとめて貼るときの区切り", selection: Binding(
            get: { isPreset ? separator : Self.custom },
            set: { value in separator = value == Self.custom ? (isPreset ? "\n---\n" : separator) : value })) {
            ForEach(Self.presets, id: \.0) { Text($0.1).tag($0.0) }
            Text("自分で決める").tag(Self.custom)
        }
        if !isPreset {
            TextField("区切り（\\n で改行、\\t でタブ）", text: Binding(
                get: { separator.replacingOccurrences(of: "\n", with: "\\n").replacingOccurrences(of: "\t", with: "\\t") },
                set: { separator = $0.replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "\\t", with: "\t") }))
        }
    }
}
