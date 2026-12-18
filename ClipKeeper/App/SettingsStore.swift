import Foundation
import Combine
import ClipKeeperCore

/// 設定を持ち、変わったら少し待ってから保存する。変更はすぐ各部へ伝わる。
@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: AppSettings {
        didSet { if settings != oldValue { scheduleSave() } }
    }
    private let url: URL
    private var saveWork: DispatchWorkItem?

    init(url: URL) {
        self.url = url
        self.settings = SettingsIO.load(from: url)
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    func saveNow() {
        saveWork?.cancel()
        do {
            try SettingsIO.save(settings, to: url)
        } catch {
            AppLog.error("設定の保存に失敗: \(error)")
        }
    }

    func exportSettings(to target: URL) throws {
        try SettingsIO.encode(settings).write(to: target, options: .atomic)
    }

    func importSettings(from source: URL) throws {
        settings = try SettingsIO.decode(Data(contentsOf: source))
    }
}
