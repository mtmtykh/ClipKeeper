import SwiftUI
import ClipKeeperCore

struct OCRPage: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var worker: OCRWorker

    private static let languageNames: [String: String] = [
        "ja-JP": "日本語", "en-US": "英語", "zh-Hans": "中国語（簡体）", "zh-Hant": "中国語（繁体）",
        "ko-KR": "韓国語", "fr-FR": "フランス語", "de-DE": "ドイツ語", "es-ES": "スペイン語",
        "it-IT": "イタリア語", "pt-BR": "ポルトガル語",
    ]

    /// 画面の言語での言語名（英語の画面なら Japanese、日本語の画面なら日本語）。
    static func displayName(_ code: String) -> String {
        let ui = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "ja")
        if ui.language.languageCode?.identifier == "ja", let name = languageNames[code] { return name }
        let id = code.hasPrefix("zh") ? code : String(code.prefix(2))
        return ui.localizedString(forIdentifier: id) ?? languageNames[code] ?? code
    }

    var body: some View {
        Form {
            Section {
                Toggle("履歴の画像の中の文字を読み取る", isOn: $store.settings.ocr.enabled)
                Text("読み取った文字は検索に入ります。読み取りは Mac の中だけで行い、通信しません。")
                    .settingsNote().foregroundStyle(.secondary)
                LabeledContent("まだ読み取っていない画像") {
                    HStack {
                        Text("\(worker.pending) 件")
                        if worker.isRunning { ProgressView().controlSize(.small) }
                    }
                }
            }
            Section("認識の精度") {
                Picker("精度", selection: $store.settings.ocr.level) {
                    Text("正確さ重視").tag(RecognitionLevel.accurate)
                    Text("速さ重視").tag(RecognitionLevel.fast)
                }
                .pickerStyle(.radioGroup)
                Text("精度を変えても、すでに読み取った画像は読み直しません。")
                    .settingsNote().foregroundStyle(.secondary)
            }
            Section("読み取る言語") {
                ForEach(TextRecognizer.supportedLanguages(level: store.settings.ocr.level), id: \.self) { code in
                    Toggle(Self.displayName(code), isOn: Binding(
                        get: { store.settings.ocr.languages.contains(code) },
                        set: { on in
                            var list = store.settings.ocr.languages.filter { $0 != code }
                            if on { list.append(code) }
                            if !list.isEmpty { store.settings.ocr.languages = list }
                        }))
                }
                Text("先に並んでいる言語ほど優先されます。少なくとも1つは選んでください。")
                    .settingsNote().foregroundStyle(.secondary)
            }
            Section("画面の文字をコピー") {
                LabeledContent("キー", value: store.settings.keyBindings[.captureScreenText]?.displayString ?? String(localized: "なし"))
                Text("キーを押して画面の範囲をドラッグで選ぶと、その中の文字を読み取ってコピーし、履歴にも入れます。「画面収録」の許可が必要です。")
                    .settingsNote().foregroundStyle(.secondary)
            }
            ResetPageButton { store.settings.ocr = OCRSettings() }
        }
        .onAppear { worker.refreshCount() }
    }
}
