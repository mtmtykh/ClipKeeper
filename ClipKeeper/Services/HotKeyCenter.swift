import AppKit
import Carbon
import ClipKeeperCore

/// ただ押すだけの全体のキーを Carbon の RegisterEventHotKey で登録する。
@MainActor
final class HotKeyCenter {
    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: () -> Void] = [:]
    private var nextID: UInt32 = 1
    private var eventHandler: EventHandlerRef?
    /// 登録できなかった操作（ほかのアプリが使っているなど）。
    private(set) var failedActions: Set<ActionID> = []
    /// 登録できなかったスニペットのフォルダのキー（フォルダの uuid）。
    private(set) var failedFolders: Set<String> = []

    private static let signature: OSType = 0x434C504B // "CLPK"

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // 呼ばれた先で自分を取り出せるよう、自分を userData に入れる（HotKeyCenter はアプリが閉じるまで生きる）。
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard status == noErr, let userData else { return status }
            let id = hotKeyID.id
            let center = Unmanaged<HotKeyCenter>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { MainActor.assumeIsolated { center.fire(id) } }
            return noErr
        }, 1, &spec, me, &eventHandler)
    }

    func fire(_ id: UInt32) {
        handlers[id]?()
    }

    /// 割り当ての表から登録し直す。`folders` は、スニペットのフォルダを開くキー（フォルダの uuid → すること）。
    func apply(_ bindings: KeyBindings, actions: [ActionID: () -> Void], folders: [String: () -> Void] = [:]) {
        unregisterAll()
        failedActions = []
        failedFolders = []
        for (uuid, shortcut) in bindings.snippetFolderShortcuts {
            guard let handler = folders[uuid], !shortcut.isDigits, !shortcut.doublePress else { continue }
            if !register(shortcut, handler: handler) {
                failedFolders.insert(uuid)
                AppLog.error("スニペットのフォルダのキー \(shortcut.displayString) を登録できませんでした")
            }
        }
        for (action, handler) in actions {
            guard let shortcut = bindings[action], !shortcut.isDigits, !shortcut.doublePress else { continue }
            if !register(shortcut, handler: handler) {
                failedActions.insert(action)
                AppLog.error("全体のキー \(shortcut.displayString)（\(action.rawValue)）を登録できませんでした")
            }
        }
    }

    func unregisterAll() {
        for ref in refs.values { UnregisterEventHotKey(ref) }
        refs.removeAll()
        handlers.removeAll()
    }

    private func register(_ shortcut: Shortcut, handler: @escaping () -> Void) -> Bool {
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), Self.carbonModifiers(shortcut.modifiers),
                                         EventHotKeyID(signature: Self.signature, id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return false }
        refs[id] = ref
        handlers[id] = handler
        return true
    }

    static func carbonModifiers(_ m: Modifiers) -> UInt32 {
        var result: UInt32 = 0
        if m.contains(.command) { result |= UInt32(cmdKey) }
        if m.contains(.shift) { result |= UInt32(shiftKey) }
        if m.contains(.option) { result |= UInt32(optionKey) }
        if m.contains(.control) { result |= UInt32(controlKey) }
        return result
    }
}

extension Modifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        var m: Modifiers = []
        if flags.contains(.command) { m.insert(.command) }
        if flags.contains(.shift) { m.insert(.shift) }
        if flags.contains(.option) { m.insert(.option) }
        if flags.contains(.control) { m.insert(.control) }
        self = m
    }
}
