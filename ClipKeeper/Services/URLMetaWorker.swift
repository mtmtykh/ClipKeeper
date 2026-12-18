import AppKit
import LinkPresentation
import UniformTypeIdentifiers
import ClipKeeperCore

/// URL のページの題名・アイコンを LinkPresentation で、説明をページの頭の meta から取る。
/// ネットにつなぐので、設定でオフにできる。1件ずつ順に取る。
@MainActor
final class URLMetaWorker {
    private let store: ClipStore
    private let settingsStore: SettingsStore
    private var running = false
    /// 情報を取って保存したとき（一覧を読み直すため）。
    var onSaved: (() -> Void)?

    init(store: ClipStore, settingsStore: SettingsStore) {
        self.store = store
        self.settingsStore = settingsStore
    }

    func kick() {
        guard settingsStore.settings.url.fetchMetadata, !running else { return }
        running = true
        Task { @MainActor in
            defer { running = false }
            while settingsStore.settings.url.fetchMetadata,
                  let next = try? store.urlsAwaitingMeta(limit: 1).first {
                await fetch(id: next.id, urlString: next.url)
            }
        }
    }

    private func fetch(id: Int64, urlString: String) async {
        guard let url = URL(string: urlString), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            try? store.saveURLMeta(clipID: id, title: nil, summary: nil, icon: nil, failed: true)
            return
        }
        let provider = LPMetadataProvider()
        provider.timeout = 10
        provider.shouldFetchSubresources = true
        var title: String?
        var icon: Data?
        var failed = false
        do {
            let meta = try await provider.startFetchingMetadata(for: url)
            title = meta.title
            if let iconProvider = meta.iconProvider {
                icon = await Self.loadIcon(iconProvider)
            }
        } catch {
            AppLog.info("URL の情報を取れませんでした: \(error.localizedDescription)")
            failed = true
        }
        let summary = await Self.fetchDescription(url)
        try? store.saveURLMeta(clipID: id, title: title, summary: summary, icon: icon, failed: failed && summary == nil)
        onSaved?()
    }

    /// アイコンを小さな PNG にする。
    private static func loadIcon(_ provider: NSItemProvider) async -> Data? {
        await withCheckedContinuation { cont in
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                guard let data, let image = ImageEditing.load(data),
                      let small = ImageEditing.resize(image, width: min(image.width, 64), height: min(image.height, 64)),
                      let png = ImageEditing.encode(small, format: .png, quality: 1) else {
                    cont.resume(returning: nil); return
                }
                cont.resume(returning: png)
            }
        }
    }

    /// ページの頭の <meta name="description"> か og:description を読む（先頭の 256KB だけ）。
    nonisolated static func fetchDescription(_ url: URL) async -> String? {
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("bytes=0-262143", forHTTPHeaderField: "Range")
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              (http.value(forHTTPHeaderField: "Content-Type") ?? "text/html").contains("html") else { return nil }
        let html = String(decoding: data.prefix(262_144), as: UTF8.self)
        return HTMLMeta.description(in: html)
    }
}
