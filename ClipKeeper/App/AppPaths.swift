import Foundation

/// 保存場所。起動引数 `-dataDirectory <場所>` で差し替えられる（試験用）。
enum AppPaths {
    static let dataDirectory: URL = {
        if let custom = LaunchOptions.dataDirectory {
            return URL(fileURLWithPath: (custom as NSString).expandingTildeInPath, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("ClipKeeper", isDirectory: true)
    }()

    static var database: URL { dataDirectory.appendingPathComponent("history.sqlite") }
    static var images: URL { dataDirectory.appendingPathComponent("Images", isDirectory: true) }
    static var snippetImages: URL { dataDirectory.appendingPathComponent("SnippetImages", isDirectory: true) }
    /// iCloud Drive の同期ファイル（暗号化されない）。
    static var iCloudDrive: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    }
    static var iCloudSnippets: URL { iCloudDrive.appendingPathComponent("ClipKeeper/snippets.json") }
    static var settings: URL { dataDirectory.appendingPathComponent("settings.json") }
    static var logs: URL { dataDirectory.appendingPathComponent("Logs", isDirectory: true) }
}
