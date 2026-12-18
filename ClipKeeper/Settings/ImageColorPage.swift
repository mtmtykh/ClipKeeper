import SwiftUI
import ClipKeeperCore

struct ImageColorPage: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section("編集画面") {
                Toggle("⌘C を続けて2回押したら編集画面を開く", isOn: $store.settings.editor.quickEditEnabled)
                LabeledContent("2回と見なす間隔") {
                    HStack {
                        Slider(value: $store.settings.editor.quickEditInterval, in: EditorSettings.intervalRange, step: 0.05)
                        Text(String(format: String(localized: "%.2f 秒"), store.settings.editor.quickEditInterval)).monospacedDigit().frame(width: 60)
                    }
                }
                .disabled(!store.settings.editor.quickEditEnabled)
                Text("「入力監視」の許可が必要です。パネルでは ⌘E で選んだ項目を編集できます。")
                    .settingsNote().foregroundStyle(.secondary)
            }
            Section("画像の変換") {
                Picker("最初に選ばれている形式", selection: $store.settings.editor.imageFormat) {
                    ForEach(ImageFormat.allCases, id: \.self) { f in
                        Text(f.isWritable ? f.rawValue.uppercased() : String(localized: "\(f.rawValue.uppercased())（この Mac では書き出せません）"))
                            .tag(f).selectionDisabled(!f.isWritable)
                    }
                }
                LabeledContent("品質") {
                    HStack {
                        Slider(value: $store.settings.editor.imageQuality, in: 0.05...1)
                        Text("\(Int(store.settings.editor.imageQuality * 100))").monospacedDigit().frame(width: 30)
                    }
                }
            }
            Section("色") {
                Picker("色をコピーするときの形式", selection: $store.settings.editor.colorFormat) {
                    Text("HEX").tag(ColorFormat.hex)
                    Text("RGB").tag(ColorFormat.rgb)
                    Text("HSL").tag(ColorFormat.hsl)
                    Text("OKLCH").tag(ColorFormat.oklch)
                }
                Text("⌃⌘C の色のスポイトで取った色を、この形式でコピーします。")
                    .settingsNote().foregroundStyle(.secondary)
            }
            Section("URL") {
                Toggle("ページの題名・アイコン・説明を取る", isOn: $store.settings.url.fetchMetadata)
                Toggle("DOI や arXiv の番号から BibTeX を取る（doi.org につなぐ）", isOn: $store.settings.url.fetchBibTeX)
                Text("オンにすると、URL をコピーしたときにそのページへつなぎます。")
                    .settingsNote().foregroundStyle(.secondary)
            }
            ResetPageButton {
                store.settings.editor = EditorSettings()
                store.settings.url = URLSettings()
            }
        }
    }
}

struct RecentFilesPage: View {
    @ObservedObject var store: SettingsStore
    @State private var selection: String?

    var body: some View {
        Form {
            Section("並べるフォルダ") {
                List(store.settings.recentFiles.folders, id: \.self, selection: $selection) { path in
                    Label(path, systemImage: "folder")
                }
                .frame(minHeight: 120)
                HStack {
                    Button("追加…", action: add)
                    Button("削除") {
                        store.settings.recentFiles.folders.removeAll { $0 == selection }
                        selection = nil
                    }
                    .disabled(selection == nil)
                }
            }
            Section {
                Stepper(value: $store.settings.recentFiles.limit, in: 10...500, step: 10) {
                    LabeledContent("表示する件数", value: "\(store.settings.recentFiles.limit) 件")
                }
                Text("パネルの「最近のファイル」タブに、新しい順に並べます。Enter でファイルとして貼り付け、ドラッグでほかのアプリへ渡せます。")
                    .settingsNote().foregroundStyle(.secondary)
            }
            ResetPageButton { store.settings.recentFiles = RecentFilesSettings() }
        }
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        for url in panel.urls {
            var path = url.path
            if path.hasPrefix(home) { path = "~" + path.dropFirst(home.count) }
            if !store.settings.recentFiles.folders.contains(path) { store.settings.recentFiles.folders.append(path) }
        }
    }
}
