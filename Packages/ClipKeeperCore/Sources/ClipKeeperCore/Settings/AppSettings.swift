import Foundation

public enum PanelPosition: String, Codable, CaseIterable, Sendable {
    case cursor
    case screenCenter
    case lastPosition
}

public enum AppearanceMode: String, Codable, CaseIterable, Sendable {
    case system
    case light
    case dark
}

/// 設定画面の文字の大きさ。
public enum SettingsTextSize: String, Codable, CaseIterable, Sendable {
    case standard, large, extraLarge

    /// 本文の大きさ（pt）
    public var body: Double {
        switch self {
        case .standard: return 13
        case .large: return 15
        case .extraLarge: return 17
        }
    }

    /// 説明の文の大きさ（pt）
    public var note: Double {
        switch self {
        case .standard: return 11
        case .large: return 13
        case .extraLarge: return 15
        }
    }
}

public enum RetentionPeriod: String, Codable, CaseIterable, Sendable {
    case day, week, month, threeMonths, year, forever

    public var interval: TimeInterval? {
        let day: TimeInterval = 86_400
        switch self {
        case .day: return day
        case .week: return day * 7
        case .month: return day * 30
        case .threeMonths: return day * 90
        case .year: return day * 365
        case .forever: return nil
        }
    }
}

public struct GeneralSettings: Codable, Equatable, Sendable {
    public var launchAtLogin = false
    public var showMenuBarIcon = true
    public var showDockIcon = false
    public var panelPosition = PanelPosition.cursor
    public var appearance = AppearanceMode.system
    /// 設定画面の文字の大きさ
    public var settingsTextSize = SettingsTextSize.large
    public var restoreClipboardAfterPaste = false
    /// クリップボードを調べる間隔（秒）。
    public var pollingInterval = 0.4
    /// パネルの右側に詳しい表示を出すか。
    public var showDetailPane = true
    /// 押したまま選ぶとき、左右の ⇧ を両方押しながら進めるキーを押すと上へ戻る
    public var holdSelectBothShiftsReverse = true
    /// 押したまま選んで離したとき、選んでいる項目をいつも貼る（1 回だけ押して離しても 1 つ目を貼る）
    public var holdSelectReleasePastes = true
    /// まとめて貼るときの区切り。
    public var multiPasteSeparator = "\n"

    public static let pollingRange: ClosedRange<Double> = 0.1...2.0

    public init() {}
}

public struct HistorySettings: Codable, Equatable, Sendable {
    public var retention = RetentionPeriod.month
    /// 件数の上限。0 は無制限。
    public var maxItems = 1000
    public var imageRetentionSameAsText = true
    public var imageRetention = RetentionPeriod.month
    public var recordedKinds: [ClipKind] = ClipKind.allCases
    /// 一時履歴モード（画面共有のとき用）。再起動してもオンのまま残す。
    public var temporaryMode = false

    public static let maxItemChoices = [30, 100, 200, 500, 1000, 2000, 5000, 10_000, 50_000, 100_000, 0]

    public init() {}

    public var policy: RetentionPolicy {
        RetentionPolicy(
            textMaxAge: retention.interval,
            imageMaxAge: imageRetentionSameAsText ? retention.interval : imageRetention.interval,
            maxItems: maxItems > 0 ? max(30, maxItems) : nil)
    }
}

public struct ExcludedApp: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var bundleID: String
    public var name: String
    public var id: String { bundleID }

    public init(bundleID: String, name: String) {
        self.bundleID = bundleID
        self.name = name
    }
}

public struct ExclusionSettings: Codable, Equatable, Sendable {
    public var apps: [ExcludedApp] = ExclusionSettings.defaultApps
    /// 4.1 の印が付いた内容を記録しない。
    public var ignoreMarkedContent = true
    /// API キーや秘密鍵、カード番号らしい文字を記録しない。
    public var skipSecrets = true

    public static let defaultApps: [ExcludedApp] = [
        ExcludedApp(bundleID: "com.1password.1password", name: "1Password"),
        ExcludedApp(bundleID: "com.agilebits.onepassword7", name: "1Password 7"),
        ExcludedApp(bundleID: "com.bitwarden.desktop", name: "Bitwarden"),
        ExcludedApp(bundleID: "com.apple.keychainaccess", name: "キーチェーンアクセス"),
        ExcludedApp(bundleID: "com.apple.Passwords", name: "パスワード"),
    ]

    public init() {}

    public func isExcluded(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return apps.contains { $0.bundleID == bundleID }
    }
}

public struct SnippetSettings: Codable, Equatable, Sendable {
    /// iCloud Drive での同期（スニペットだけ。暗号化されない）。
    public var iCloudSync = false
    public init() {}
}

public struct OCRSettings: Codable, Equatable, Sendable {
    /// 履歴の画像の中の文字を読み取るか。
    public var enabled = true
    public var level = RecognitionLevel.accurate
    public var languages = ["ja-JP", "en-US"]
    public init() {}
}

public struct EditorSettings: Codable, Equatable, Sendable {
    /// ⌘C の2回押しで編集画面を開く。
    public var quickEditEnabled = true
    /// 2回と見なす間隔（秒）。
    public var quickEditInterval = 0.4
    /// 画像の変換で最初に選ばれている形式と品質。
    public var imageFormat = ImageFormat.png
    public var imageQuality = 0.8
    /// 色をコピーするときの形式。
    public var colorFormat = ColorFormat.hex
    public init() {}
    public static let intervalRange: ClosedRange<Double> = 0.2...1.0
}

public struct URLSettings: Codable, Equatable, Sendable {
    /// ページの題名・アイコン・説明を取る（ネットにつなぐ）。
    public var fetchMetadata = true
    /// DOI や arXiv の番号から BibTeX を取る（doi.org につなぐ）。
    public var fetchBibTeX = true
    public init() {}
}

public struct RecentFilesSettings: Codable, Equatable, Sendable {
    public var folders: [String] = ["~/Downloads", "~/Desktop"]
    public var limit = 50
    public init() {}

    public var folderURLs: [URL] {
        folders.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true) }
    }
}

/// すべての設定。型の決まった1つの構造にまとめ、JSON で保存する。
public struct AppSettings: Codable, Equatable, Sendable {
    public static let currentVersion = 3

    public var version = AppSettings.currentVersion
    public var general = GeneralSettings()
    public var history = HistorySettings()
    public var exclusions = ExclusionSettings()
    public var keyBindings = KeyBindings.defaults
    public var kindFilterKeys = KindFilterKeys()
    /// 押したまま選ぶ途中で押すと、その形ですぐ貼るキー
    public var holdActionKeys = HoldActionKeys()
    public var snippets = SnippetSettings()
    public var ocr = OCRSettings()
    public var editor = EditorSettings()
    public var url = URLSettings()
    public var recentFiles = RecentFilesSettings()
    public var academic = AcademicSettings()

    public init() {}
}
