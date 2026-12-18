import AppKit
import SwiftUI
import ClipKeeperCore

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let settingsStore: SettingsStore

    init(services: AppServices) {
        settingsStore = services.settingsStore
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 560),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = String(localized: "ClipKeeper の設定")
        window.contentViewController = NSHostingController(rootView: SettingsRootView(store: services.settingsStore, services: services))
        window.setFrameAutosaveName("ClipKeeperSettings")
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { nil }

    func show() {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        HotKeyRecordingState.isRecording = false
        settingsStore.saveNow()
    }
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case general, keys, history, exclusions, snippets, ocr, imageColor, recentFiles, academic, permissions, about
    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .general: return "一般"
        case .keys: return "キー操作"
        case .history: return "履歴"
        case .exclusions: return "除外アプリ"
        case .snippets: return "スニペット"
        case .ocr: return "文字の読み取り"
        case .imageColor: return "画像と色"
        case .recentFiles: return "最近のファイル"
        case .academic: return "研究向け"
        case .permissions: return "権限"
        case .about: return "情報"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .keys: return "keyboard"
        case .history: return "clock.arrow.circlepath"
        case .exclusions: return "hand.raised"
        case .snippets: return "text.badge.star"
        case .ocr: return "text.viewfinder"
        case .imageColor: return "paintpalette"
        case .recentFiles: return "clock.arrow.circlepath"
        case .academic: return "graduationcap"
        case .permissions: return "lock.shield"
        case .about: return "info.circle"
        }
    }
}

/// 設定の各ページが使う、アプリ全体の部品。試し描き（--preview-settings）では nil。
private struct AppServicesKey: EnvironmentKey {
    static let defaultValue: AppServices? = nil
}

extension EnvironmentValues {
    var appServices: AppServices? {
        get { self[AppServicesKey.self] }
        set { self[AppServicesKey.self] = newValue }
    }
}

struct SettingsRootView: View {
    @ObservedObject var store: SettingsStore
    @State private var page: SettingsPage?
    private let services: AppServices?

    init(store: SettingsStore, services: AppServices? = nil, initialPage: SettingsPage = .general) {
        self.store = store
        self.services = services
        _page = State(initialValue: initialPage)
    }

    var body: some View {
        NavigationSplitView {
            List(SettingsPage.allCases, selection: $page) { p in
                Label {
                    Text(p.title).font(.system(size: textSize.body))
                } icon: {
                    Image(systemName: p.symbol).font(.system(size: textSize.body))
                }
                .tag(p)
                    .padding(.vertical, textSize == .standard ? 0 : 2)
            }
            .navigationSplitViewColumnWidth(textSize == .standard ? 170 : textSize == .large ? 190 : 215)
        } detail: {
            Group {
                switch page ?? .general {
                case .general: GeneralPage(store: store)
                case .keys: KeysPage(store: store)
                case .history: HistoryPage(store: store)
                case .exclusions: ExclusionsPage(store: store)
                case .snippets:
                    if let services {
                        SnippetsPage(store: store, sync: services.snippetSync, snippetStore: services.snippets)
                    } else {
                        Text("このページは、アプリを動かしているときだけ表示できます")
                    }
                case .ocr:
                    if let services {
                        OCRPage(store: store, worker: services.ocr)
                    } else {
                        Text("このページは、アプリを動かしているときだけ表示できます")
                    }
                case .imageColor: ImageColorPage(store: store)
                case .recentFiles: RecentFilesPage(store: store)
                case .academic: AcademicPage(store: store)
                case .permissions: PermissionsPage()
                case .about: AboutPage(store: store)
                }
            }
            .formStyle(.grouped)
        }
        .font(.system(size: textSize.body))
        .environment(\.settingsTextSize, textSize)
        .environment(\.appServices, services)
        .frame(minWidth: 680, minHeight: 480)
    }

    private var textSize: SettingsTextSize { store.settings.general.settingsTextSize }
}

private struct SettingsTextSizeKey: EnvironmentKey {
    static let defaultValue = SettingsTextSize.large
}

extension EnvironmentValues {
    var settingsTextSize: SettingsTextSize {
        get { self[SettingsTextSizeKey.self] }
        set { self[SettingsTextSizeKey.self] = newValue }
    }
}

/// 設定画面の説明の文（大きさは「設定画面の文字の大きさ」に合わせる）。
private struct SettingsNote: ViewModifier {
    @Environment(\.settingsTextSize) private var size
    let bold: Bool
    func body(content: Content) -> some View {
        content.font(.system(size: size.note, weight: bold ? .semibold : .regular))
    }
}

extension View {
    func settingsNote(bold: Bool = false) -> some View { modifier(SettingsNote(bold: bold)) }
}

/// 各ページの下に置く「このページを初期値に戻す」。
struct ResetPageButton: View {
    let action: () -> Void
    @State private var confirming = false

    var body: some View {
        HStack {
            Spacer()
            Button("このページを初期値に戻す") { confirming = true }
                .confirmationDialog("このページの設定を初期値に戻しますか？", isPresented: $confirming) {
                    Button("初期値に戻す", role: .destructive, action: action)
                }
        }
    }
}
