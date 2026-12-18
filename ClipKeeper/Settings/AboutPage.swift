import SwiftUI
import UniformTypeIdentifiers
import ClipKeeperCore

struct AboutPage: View {
    @ObservedObject var store: SettingsStore
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("アプリのバージョン", value: Bundle.main.appVersion)
                LabeledContent("データベースのバージョン", value: "\(AppDatabase.schemaVersion)")
                LabeledContent("保存場所") {
                    HStack {
                        Text(AppPaths.dataDirectory.path).settingsNote().textSelection(.enabled).lineLimit(1).truncationMode(.middle)
                        Button("Finder で開く") { NSWorkspace.shared.activateFileViewerSelecting([AppPaths.dataDirectory]) }
                    }
                }
            }
            Section("不具合を調べるために") {
                HStack {
                    Button("記録を書き出す…", action: exportLog)
                    Spacer()
                }
                if let message { Text(message).settingsNote().foregroundStyle(.secondary) }
                Text("記録に残すのは起動、削除、エラーの情報だけで、コピーした内容は残しません。")
                    .settingsNote().foregroundStyle(.secondary)
            }
        }
    }

    private func exportLog() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "ClipKeeper-log.txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            var text = "ClipKeeper \(Bundle.main.appVersion)\nmacOS \(ProcessInfo.processInfo.operatingSystemVersionString)\n\n"
            let old = AppPaths.logs.appendingPathComponent("clipkeeper.1.log")
            text += (try? String(contentsOf: old, encoding: .utf8)) ?? ""
            text += (try? String(contentsOf: AppLog.fileURL, encoding: .utf8)) ?? ""
            try text.write(to: url, atomically: true, encoding: .utf8)
            message = String(localized: "書き出しました")
        } catch {
            message = String(localized: "書き出せませんでした: \(error.localizedDescription)")
        }
    }
}
