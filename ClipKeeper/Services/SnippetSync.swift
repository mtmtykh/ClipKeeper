import Foundation
import ClipKeeperCore

/// スニペットを iCloud Drive のファイルで同期する。1件ずつ新しいほうを残す。
/// 履歴は同期しない。ファイルは暗号化されない。
@MainActor
final class SnippetSync: ObservableObject {
    @Published private(set) var lastSync: Date?
    @Published private(set) var lastError: String?

    private let store: SnippetStore
    private let queue = DispatchQueue(label: "ClipKeeper.sync", qos: .utility)
    private var enabled = false
    private var pollTimer: Timer?
    private var pushWork: DispatchWorkItem?
    private var lastSeenRemoteDate: Date?
    private var isMerging = false

    init(store: SnippetStore) {
        self.store = store
    }

    var isAvailable: Bool {
        FileManager.default.fileExists(atPath: AppPaths.iCloudDrive.path)
    }

    func setEnabled(_ on: Bool) {
        enabled = on
        pollTimer?.invalidate()
        pollTimer = nil
        guard on else { return }
        syncNow()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pullIfChanged() }
        }
    }

    /// こちらで変えたとき。少し待ってからまとめて書き出す。
    func localDidChange() {
        guard enabled, !isMerging else { return }
        pushWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.syncNow() }
        pushWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    private func remoteDate() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: AppPaths.iCloudSnippets.path))?[.modificationDate] as? Date
    }

    private func pullIfChanged() {
        guard enabled else { return }
        let date = remoteDate()
        if date != lastSeenRemoteDate { syncNow() }
    }

    /// 向こうの中身を取り込み、合わせた結果を書き戻す。
    func syncNow() {
        guard enabled else { return }
        guard isAvailable else {
            lastError = String(localized: "iCloud Drive が見つかりません。システム設定で iCloud Drive をオンにしてください。")
            return
        }
        let store = self.store
        let url = AppPaths.iCloudSnippets
        isMerging = true
        queue.async { [weak self] in
            var errorText: String?
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                // 手元にまだ落ちていなければ、落とすよう頼む（次の回で読む）。
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                if let data = Self.coordinatedRead(url) {
                    let remote = try SnippetArchive.decode(data)
                    let result = try store.merge(remote, notify: false)
                    if result.changed { AppLog.info("同期で取り込み: 追加 \(result.added)、更新 \(result.updated)、削除 \(result.deleted)") }
                }
                let merged = try store.exportArchive().encoded()
                try Self.coordinatedWrite(merged, to: url)
            } catch {
                errorText = String(localized: "同期できませんでした: \(error.localizedDescription)")
                AppLog.error("同期に失敗: \(error)")
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isMerging = false
                self.lastError = errorText
                if errorText == nil { self.lastSync = Date() }
                self.lastSeenRemoteDate = self.remoteDate()
                NotificationCenter.default.post(name: .snippetsDidChange, object: nil)
            }
        }
    }

    nonisolated private static func coordinatedRead(_ url: URL) -> Data? {
        var result: Data?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { u in
            result = try? Data(contentsOf: u)
        }
        return result
    }

    nonisolated private static func coordinatedWrite(_ data: Data, to url: URL) throws {
        var coordError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { u in
            do { try data.write(to: u, options: .atomic) } catch { writeError = error }
        }
        if let e = coordError ?? writeError { throw e }
    }
}

extension Notification.Name {
    static let snippetsDidChange = Notification.Name("ClipKeeper.snippetsDidChange")
}
