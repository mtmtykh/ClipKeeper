import SwiftUI
import UniformTypeIdentifiers
import ClipKeeperCore

struct SnippetsPage: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var sync: SnippetSync
    let snippetStore: SnippetStore
    @State private var counts = (folders: 0, snippets: 0)

    var body: some View {
        Form {
            Section("スニペット") {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("フォルダ \(counts.folders)、スニペット \(counts.snippets) 件")
                        Text("フォルダの中にスニペットを並べ、題名と本文、穴埋めの欄を編集します。Clipy で書き出したスニペット（XML）も読み込めます。")
                            .settingsNote().foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("スニペットを編集…") { (NSApp.delegate as? AppDelegate)?.showSnippetEditor() }
                        .controlSize(.large)
                }
                Text("パネルでは Tab でスニペットのタブに切り替え、Enter で貼ります。履歴の項目は ⌘S でスニペットに登録できます。")
                    .settingsNote().foregroundStyle(.secondary)
            }

            Section("iCloud Drive での同期") {
                Toggle("スニペットを iCloud Drive で同期する", isOn: $store.settings.snippets.iCloudSync)
                Label("iCloud Drive に置くファイル（iCloud Drive/ClipKeeper/snippets.json）は、このアプリでは暗号化されません。人に見られて困る文は入れないでください。同期するのはスニペットだけで、履歴は同期しません。",
                      systemImage: "exclamationmark.triangle")
                    .settingsNote().foregroundStyle(.orange)
                if store.settings.snippets.iCloudSync {
                    if let error = sync.lastError {
                        Text(error).settingsNote().foregroundStyle(.red)
                    } else if let last = sync.lastSync {
                        Text("最後に同期: \(last.formatted(date: .omitted, time: .standard))").settingsNote().foregroundStyle(.secondary)
                    }
                    Button("今すぐ同期") { sync.syncNow() }
                }
            }
            ResetPageButton { store.settings.snippets = SnippetSettings() }
        }
        .onAppear(perform: refreshCounts)
        .onReceive(NotificationCenter.default.publisher(for: .snippetsDidChange)) { _ in refreshCounts() }
    }

    private func refreshCounts() {
        counts = ((try? snippetStore.folders().count) ?? 0, (try? snippetStore.count()) ?? 0)
    }
}
