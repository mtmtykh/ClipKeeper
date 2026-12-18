import AppKit
import ApplicationServices

enum PermissionKind: String, CaseIterable, Identifiable {
    case accessibility
    case inputMonitoring
    case screenRecording

    var id: String { rawValue }

    var title: String {
        switch self {
        case .accessibility: return String(localized: "アクセシビリティ")
        case .inputMonitoring: return String(localized: "入力監視")
        case .screenRecording: return String(localized: "画面収録")
        }
    }

    var purpose: String {
        switch self {
        case .accessibility: return String(localized: "⌘V をほかのアプリへ送って貼り付けるために使います。")
        case .inputMonitoring: return String(localized: "「押したまま選んで貼る」で、キーを押している間と離した瞬間を見張るために使います。⌘C の2回押しの判定にも使います。")
        case .screenRecording: return String(localized: "画面の文字の読み取り（⌃⌘S）と、色のスポイトのために使います。")
        }
    }

    var settingsURL: URL {
        let anchor: String
        switch self {
        case .accessibility: anchor = "Privacy_Accessibility"
        case .inputMonitoring: anchor = "Privacy_ListenEvent"
        case .screenRecording: anchor = "Privacy_ScreenCapture"
        }
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")!
    }
}

enum Permissions {
    static func isGranted(_ kind: PermissionKind) -> Bool {
        switch kind {
        case .accessibility: return AXIsProcessTrusted()
        case .inputMonitoring: return CGPreflightListenEventAccess()
        case .screenRecording: return CGPreflightScreenCaptureAccess()
        }
    }

    /// システムの許可の問い合わせを出す（一覧にアプリを載せるため）。
    static func request(_ kind: PermissionKind) {
        switch kind {
        case .accessibility:
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        case .inputMonitoring:
            _ = CGRequestListenEventAccess()
        case .screenRecording:
            _ = CGRequestScreenCaptureAccess()
        }
    }

    static func openSettings(_ kind: PermissionKind) {
        NSWorkspace.shared.open(kind.settingsURL)
    }
}

/// 許可がないときに、何のために必要かを示してシステム設定へ案内する。
@MainActor
enum PermissionPrompter {
    private static var shownThisLaunch: Set<PermissionKind> = []

    static func explain(_ kind: PermissionKind, force: Bool = false) {
        guard force || !shownThisLaunch.contains(kind) else { return }
        shownThisLaunch.insert(kind)
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = String(localized: "「\(kind.title)」の許可が必要です")
        alert.informativeText = kind.purpose + "\n\n" + String(localized: "システム設定で ClipKeeper をオンにしてください。許可されるまではこの機能だけが止まり、ほかの機能は使えます。選んだ項目はクリップボードに入っているので、⌘V で貼り付けられます。")
        alert.addButton(withTitle: String(localized: "システム設定を開く"))
        alert.addButton(withTitle: String(localized: "あとで"))
        if alert.runModal() == .alertFirstButtonReturn {
            Permissions.request(kind)
            Permissions.openSettings(kind)
        }
    }
}
