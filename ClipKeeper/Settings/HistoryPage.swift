import SwiftUI
import ClipKeeperCore

extension RetentionPeriod {
    var title: LocalizedStringKey {
        switch self {
        case .day: return "1日"
        case .week: return "1週間"
        case .month: return "1か月"
        case .threeMonths: return "3か月"
        case .year: return "1年"
        case .forever: return "無期限"
        }
    }
}

struct HistoryPage: View {
    @ObservedObject var store: SettingsStore
    @Environment(\.appServices) private var services
    @State private var count = 0
    @State private var bytes: Int64 = 0
    @State private var confirmStep = 0

    var body: some View {
        Form {
            Section {
                Toggle("一時履歴モード", isOn: $store.settings.history.temporaryMode)
                Text("画面共有のときに使います。オンの間は普段の履歴とピン留めを隠し、新しいコピーだけを別に記録します。オフにすると一時履歴を消して元に戻ります。メニューバーのアイコンがオレンジ色に変わります。")
                    .settingsNote().foregroundStyle(.secondary)
            }
            Section("保存期間と件数") {
                Picker("保存期間", selection: $store.settings.history.retention) {
                    ForEach(RetentionPeriod.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("件数の上限", selection: $store.settings.history.maxItems) {
                    ForEach(HistorySettings.maxItemChoices, id: \.self) { n in
                        Text(n == 0 ? String(localized: "無制限") : String(localized: "\(n) 件")).tag(n)
                    }
                }
                Toggle("画像もテキストと同じ期間にする", isOn: $store.settings.history.imageRetentionSameAsText)
                if !store.settings.history.imageRetentionSameAsText {
                    Picker("画像の保存期間", selection: $store.settings.history.imageRetention) {
                        ForEach(RetentionPeriod.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
                Text("ピン留めした項目は期間と件数に関係なく残ります。古い項目は裏で消します。")
                    .settingsNote().foregroundStyle(.secondary)
            }
            Section("記録する種類") {
                ForEach(ClipKind.allCases, id: \.self) { kind in
                    Toggle(isOn: kindBinding(kind)) {
                        Label(kind.title, systemImage: kind.symbolName)
                    }
                }
            }
            Section("保存場所") {
                LabeledContent("件数", value: String(localized: "\(count) 件"))
                LabeledContent("使っている容量", value: ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                LabeledContent("場所") {
                    HStack {
                        Text(AppPaths.dataDirectory.path).settingsNote().textSelection(.enabled).lineLimit(1).truncationMode(.middle)
                        Button("Finder で開く") { NSWorkspace.shared.activateFileViewerSelecting([AppPaths.dataDirectory]) }
                    }
                }
            }
            Section {
                HStack {
                    Spacer()
                    Button("履歴をすべて消す…", role: .destructive) { confirmStep = 1 }
                }
            }
            Section("暗号化") {
                LabeledContent("履歴のデータベース", value: AppServices.encryptionStatus)
                Text("鍵はこの Mac のキーチェーンに置いています。次のものは暗号化されません。")
                    .settingsNote().foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("・画像の本体ファイル")
                    Text("・スニペットの書き出しファイル")
                    Text("・iCloud Drive の同期ファイル")
                }
                .settingsNote().foregroundStyle(.secondary)
            }
            ResetPageButton { store.settings.history = HistorySettings() }
        }
        .onAppear(perform: refreshStats)
        .alert("履歴をすべて消しますか？", isPresented: Binding(get: { confirmStep == 1 }, set: { if !$0 && confirmStep == 1 { confirmStep = 0 } })) {
            Button("続ける", role: .destructive) { DispatchQueue.main.async { confirmStep = 2 } }
            Button("やめる", role: .cancel) { confirmStep = 0 }
        } message: {
            Text("ピン留めした項目を除く、すべての履歴と画像を消します。")
        }
        .alert("本当に消しますか？元には戻せません。", isPresented: Binding(get: { confirmStep == 2 }, set: { if !$0 && confirmStep == 2 { confirmStep = 0 } })) {
            Button("消す", role: .destructive) { deleteAll() }
            Button("やめる", role: .cancel) { confirmStep = 0 }
        }
    }

    private func kindBinding(_ kind: ClipKind) -> Binding<Bool> {
        Binding(
            get: { store.settings.history.recordedKinds.contains(kind) },
            set: { on in
                var kinds = Set(store.settings.history.recordedKinds)
                if on { kinds.insert(kind) } else { kinds.remove(kind) }
                store.settings.history.recordedKinds = ClipKind.allCases.filter(kinds.contains)
            })
    }

    private func deleteAll() {
        confirmStep = 0
        do {
            guard let services else { return }
            try services.store.deleteAllUnpinned()
            services.onHistoryChanged?()
            AppLog.info("履歴をすべて消しました")
        } catch {
            AppLog.error("履歴の消去に失敗: \(error)")
        }
        refreshStats()
    }

    private func refreshStats() {
        guard let store = services?.store else { return }
        DispatchQueue.global(qos: .utility).async {
            let c = (try? store.count()) ?? 0
            let size = Self.directorySize(AppPaths.dataDirectory)
            DispatchQueue.main.async {
                count = c
                bytes = size
            }
        }
    }

    nonisolated static func directorySize(_ url: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in e {
            total += Int64((try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize) ?? 0)
        }
        return total
    }
}
