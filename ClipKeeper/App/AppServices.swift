import AppKit
import ClipKeeperCore

/// アプリ全体で共有する部品。
@MainActor
final class AppServices {
    let settingsStore: SettingsStore
    let database: AppDatabase
    let store: ClipStore
    let snippets: SnippetStore
    let snippetSync: SnippetSync
    let monitor: ClipboardMonitor
    let pasteService: PasteService
    let hotKeys = HotKeyCenter()
    let ocr: OCRWorker
    let urlMeta: URLMetaWorker
    private(set) lazy var screenText = ScreenTextCapture(services: self)
    /// 一覧が変わったことを知らせる（パネルが開いていれば読み直す）。
    var onHistoryChanged: (() -> Void)?

    /// 暗号化の状態（設定画面に出す）。
    private(set) static var encryptionStatus = String(localized: "暗号化しています（SQLCipher、鍵はキーチェーン）")

    /// キーチェーンの鍵で暗号化して開く。平文の古い履歴は、初回に暗号化して移し替える。
    private static func openDatabase() throws -> AppDatabase {
        let url = AppPaths.database
        do {
            let key = try DatabaseKey.loadOrCreate()
            let before = DatabaseEncryption.state(at: url)
            let db = try AppDatabase.open(at: url, key: key)
            if before == .plaintext { AppLog.info("履歴のデータベースを暗号化して移し替えました") }
            return db
        } catch {
            AppLog.error("暗号化したデータベースを開けませんでした: \(error)")
            // 鍵を取れないときでも、平文のままなら動かし続ける
            if DatabaseEncryption.state(at: url) != .encrypted {
                encryptionStatus = String(localized: "鍵を取り出せなかったため、暗号化せずに開いています")
                return try AppDatabase.open(at: url)
            }
            throw error
        }
    }

    init() throws {
        try FileManager.default.createDirectory(at: AppPaths.dataDirectory, withIntermediateDirectories: true)
        settingsStore = SettingsStore(url: AppPaths.settings)
        database = try Self.openDatabase()
        store = ClipStore(database: database, imagesDirectory: AppPaths.images)
        snippets = SnippetStore(database: database, imagesDirectory: AppPaths.snippetImages)
        try snippets.ensureDefaultFolder(name: String(localized: "定型文"))
        snippetSync = SnippetSync(store: snippets)
        monitor = ClipboardMonitor(store: store, settingsStore: settingsStore)
        pasteService = PasteService(store: store, settingsStore: settingsStore, monitor: monitor)
        ocr = OCRWorker(store: store, settingsStore: settingsStore)
        urlMeta = URLMetaWorker(store: store, settingsStore: settingsStore)
        monitor.onPruneDue = { [weak self] in self?.prune() }
        urlMeta.onSaved = { [weak self] in self?.onHistoryChanged?() }
    }

    var settings: AppSettings { settingsStore.settings }

    // MARK: - 古い項目の削除（裏で行う）

    private let maintenanceQueue = DispatchQueue(label: "ClipKeeper.maintenance", qos: .utility)
    private var pruneTimer: Timer?

    func startMaintenance() {
        pruneTimer?.invalidate()
        pruneTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.prune() }
        }
        prune()
        let store = self.store
        let snippets = self.snippets
        let temporaryMode = settings.history.temporaryMode
        maintenanceQueue.async {
            // 一時履歴モードがオフなのに一時履歴が残っていれば（途中で落ちたときなど）消す。
            if !temporaryMode { try? store.deleteTemporary() }
            _ = try? snippets.removeOrphanImages()
            if let removed = try? store.removeOrphanImages(), removed > 0 {
                AppLog.info("参照のない画像ファイルを \(removed) 個消しました")
            }
        }
    }

    func prune() {
        let policy = settings.history.policy
        let store = self.store
        maintenanceQueue.async {
            do {
                let removed = try store.prune(policy: policy)
                if removed > 0 {
                    AppLog.info("保存期間・件数の上限により \(removed) 件を消しました")
                    DispatchQueue.main.async { [weak self] in self?.onHistoryChanged?() }
                }
            } catch {
                AppLog.error("古い項目の削除に失敗: \(error)")
            }
        }
    }
}
