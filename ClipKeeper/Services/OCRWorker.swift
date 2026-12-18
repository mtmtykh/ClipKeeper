import Foundation
import ClipKeeperCore

/// 履歴の画像の中の文字を、裏で1件ずつ順番に読み取る。
@MainActor
final class OCRWorker: ObservableObject {
    @Published private(set) var pending = 0
    @Published private(set) var isRunning = false
    private let store: ClipStore
    private let settingsStore: SettingsStore
    private let queue = DispatchQueue(label: "ClipKeeper.ocr", qos: .utility)

    init(store: ClipStore, settingsStore: SettingsStore) {
        self.store = store
        self.settingsStore = settingsStore
    }

    /// 読み取っていない画像があれば始める。
    func kick() {
        let settings = settingsStore.settings.ocr
        guard settings.enabled, !isRunning else { refreshCount(); return }
        isRunning = true
        let store = self.store
        let settingsStore = self.settingsStore
        queue.async { [weak self] in
            var processed = 0
            while true {
                guard let batch = try? store.imagesAwaitingOCR(limit: 5), !batch.isEmpty else { break }
                for entry in batch {
                    let still = DispatchQueue.main.sync { settingsStore.settings.ocr }
                    guard still.enabled else { break }
                    let url = store.imagesDirectory.appendingPathComponent(entry.imagePath)
                    let text = (try? TextRecognizer.recognize(fileAt: url, level: still.level, languages: still.languages)) ?? ""
                    do {
                        try store.saveOCR(clipID: entry.id, text: text, level: still.level)
                    } catch {
                        AppLog.error("読み取り結果の保存に失敗: \(error)")
                    }
                    processed += 1
                }
                let enabled = DispatchQueue.main.sync { settingsStore.settings.ocr.enabled }
                if !enabled { break }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRunning = false
                if processed > 0 { AppLog.info("画像 \(processed) 件の文字を読み取りました") }
                self.refreshCount()
            }
        }
    }

    func refreshCount() {
        let store = self.store
        queue.async { [weak self] in
            let n = (try? store.ocrPendingCount()) ?? 0
            DispatchQueue.main.async { self?.pending = n }
        }
    }
}
