import AppKit
import ClipKeeperCore

/// クリップボードの変化を changeCount で見張り、履歴に記録する。
@MainActor
final class ClipboardMonitor {
    private let store: ClipStore
    private let pasteboard = NSPasteboard.general
    private var timer: Timer?
    private var lastChangeCount: Int
    private let queue = DispatchQueue(label: "ClipKeeper.capture", qos: .userInitiated)
    private var recordsSincePrune = 0

    var onRecorded: (() -> Void)?

    /// macOS のスクリーンショット（⌃⌘⇧3/4 など）の画面が最後に動いていた時刻
    private var lastScreenshotUI = Date.distantPast
    static let screenshotBundleID = "com.apple.screencaptureui"

    private let settingsStore: SettingsStore
    /// 記録が 20 件たまるたびに呼ぶ（古い項目を消すため）。
    var onPruneDue: (() -> Void)?

    init(store: ClipStore, settingsStore: SettingsStore) {
        self.store = store
        self.settingsStore = settingsStore
        self.lastChangeCount = NSPasteboard.general.changeCount
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == Self.screenshotBundleID else { return }
                MainActor.assumeIsolated { self?.lastScreenshotUI = Date() }
            }
        }
    }

    /// スクリーンショットをクリップボードに入れたところか（画像だけで、スクリーンショットの画面が今か直前まで動いていた）。
    /// このときは前に出ているアプリがコピーしたのではないので、除外アプリの判定に使わない。
    private func isScreenshot(types: [NSPasteboard.PasteboardType]) -> Bool {
        let imageOnly: Set<String> = ["public.png", "public.tiff", "Apple PNG pasteboard type", "NeXT TIFF v4.0 pasteboard type"]
        guard !types.isEmpty, types.allSatisfy({ imageOnly.contains($0.rawValue) }) else { return false }
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.screenshotBundleID).isEmpty
        return running || Date().timeIntervalSince(lastScreenshotUI) < 5
    }

    func start(interval: TimeInterval) {
        timer?.invalidate()
        let clamped = min(max(interval, GeneralSettings.pollingRange.lowerBound), GeneralSettings.pollingRange.upperBound)
        let timer = Timer(timeInterval: clamped, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer.tolerance = clamped * 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// 自分で書き込んだ直後に呼び、その変化を記録しないようにする。
    func skipCurrentChange() {
        lastChangeCount = pasteboard.changeCount
    }

    func check() {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count

        let settings = settingsStore.settings
        // 除外アプリの判定はコピーした時点で前に出ているアプリで行い、内容は読まない。
        let front = NSWorkspace.shared.frontmostApplication
        let types = pasteboard.types ?? []
        let screenshot = isScreenshot(types: types)
        if !screenshot && settings.exclusions.isExcluded(front?.bundleIdentifier) { return }

        if PasteboardReader.skipReason(types: types, ignoreMarked: settings.exclusions.ignoreMarkedContent) != nil { return }

        let raw = PasteboardReader.readRaw(from: pasteboard)
        let source = screenshot
            ? SourceApp(bundleID: Self.screenshotBundleID, name: String(localized: "スクリーンショット"))
            : SourceApp(bundleID: front?.bundleIdentifier, name: front?.localizedName)
        let kinds = Set(settings.history.recordedKinds)
        let temporary = settings.history.temporaryMode
        let academic = settings.academic
        let skipSecrets = settings.exclusions.skipSecrets
        let store = self.store
        queue.async { [weak self] in
            guard var capture = PasteboardReader.capture(from: raw), kinds.contains(capture.kind) else { return }
            // API キーなど秘密らしい文は記録しない（中身は記録に残さず、種類だけ）
            if skipSecrets, capture.kind == .text || capture.kind == .url, let kind = SecretDetector.detect(capture.text) {
                AppLog.info("秘密らしい文（\(kind.rawValue)）なので記録しませんでした")
                return
            }
            // 研究向けの自動整形: 整えた文を記録してクリップボードも差し替え、元の文は Raw として残す
            var rawText: String?
            if capture.kind == .text, let formatted = TextTransform.autoFormat(capture.text, sourceBundleID: source.bundleID, settings: academic) {
                rawText = capture.text
                capture = .text(formatted)
            }
            do {
                let result = try store.record(capture, source: source, temporary: temporary)
                if let rawText { try store.saveRaw(clipID: result.id, rawText: rawText) }
            } catch {
                AppLog.error("記録に失敗: \(error)")
                return
            }
            DispatchQueue.main.async {
                if rawText != nil { self?.replaceClipboard(with: capture.text, ifStill: count) }
                self?.didRecord()
            }
        }
    }

    /// 自動整形した文でクリップボードを差し替える（その間にほかのコピーがなければ）。
    private func replaceClipboard(with text: String, ifStill changeCount: Int) {
        guard pasteboard.changeCount == changeCount else { return }
        pasteboard.clearContents()
        pasteboard.declareTypes([.string, PasteboardReader.ownMarkerType], owner: nil)
        pasteboard.setString(text, forType: .string)
        pasteboard.setData(Data(), forType: PasteboardReader.ownMarkerType)
        skipCurrentChange()
    }

    private func didRecord() {
        onRecorded?()
        recordsSincePrune += 1
        if recordsSincePrune >= 20 {
            recordsSincePrune = 0
            onPruneDue?()
        }
    }
}
