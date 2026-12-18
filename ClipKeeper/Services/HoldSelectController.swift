import AppKit
import ClipKeeperCore

/// 「押したまま選んで貼る」。CGEventTap で修飾キーを押している間と離した瞬間を見張る。
/// 入力監視の許可がないときは、この機能だけを止める。
@MainActor
final class HoldSelectController {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var machine = HoldSelectMachine(holdModifiers: [.command, .shift], advanceKey: KeyCodes.v, reverseKey: KeyCodes.up)
    private var enabled = false
    // ⌘C の2回押し（すぐ編集）
    private var quickEdit: Shortcut?
    private var doublePress = DoublePressDetector(interval: 0.4)
    // 修飾キーだけの2回押し（⌥ ×2 など）。全体のキーやスニペットのフォルダに割り当てられる
    private var modifierTaps: [Modifiers: () -> Void] = [:]
    private var modifierTap = ModifierTapDetector()
    private var holdOrQuickEditEnabled = false
    private var retryTimer: Timer?
    private let panel: PanelController
    /// 動き出したり止まったりしたとき。
    var onStateChange: (() -> Void)?

    init(panel: PanelController) {
        self.panel = panel
    }

    var isRunning: Bool { tap != nil }
    /// 使う設定なのに、入力監視の許可がなくて止まっているか。
    var isWaitingForPermission: Bool { enabled && !isRunning }

    /// 割り当てや設定が変わったら呼ぶ。押したまま選ぶ操作か、すぐ編集のどちらかが使われていれば見張る。
    func configure(_ settings: AppSettings) {
        let bindings = settings.keyBindings
        if let hold = bindings[.holdSelect], !hold.modifiers.isEmpty {
            machine = HoldSelectMachine(holdModifiers: hold.modifiers, advanceKey: hold.keyCode,
                                        reverseKey: bindings.effective(.holdSelectReverse)?.keyCode,
                                        bothShiftsReverse: settings.general.holdSelectBothShiftsReverse)
            let reverse = bindings.effective(.holdSelectReverse)?.keyCode
            machine.actionKeys = Dictionary(
                settings.holdActionKeys.entries
                    .filter { !HoldActionKeys.isReserved($0.keyCode, advance: hold.keyCode, reverse: reverse) && $0.keyCode != settings.holdActionKeys.keepOpen }
                    .map { ($0.keyCode, $0.action) },
                uniquingKeysWith: { first, _ in first })
            machine.releasePastesSelection = settings.general.holdSelectReleasePastes
            let keep = settings.holdActionKeys.keepOpen
            machine.keepOpenKey = HoldActionKeys.isReserved(keep, advance: hold.keyCode, reverse: reverse) ? nil : keep
        } else {
            machine = HoldSelectMachine(holdModifiers: [], advanceKey: -1, reverseKey: nil)
        }
        quickEdit = settings.editor.quickEditEnabled ? bindings[.quickEdit] : nil
        doublePress = DoublePressDetector(interval: settings.editor.quickEditInterval)
        holdOrQuickEditEnabled = bindings[.holdSelect] != nil || quickEdit != nil
        updateEnabled()
    }

    /// 修飾キーだけの2回押しと、そのときにすることを決める（AppDelegate が全体のキーを登録するときに呼ぶ）。
    func setModifierTaps(_ taps: [Modifiers: () -> Void]) {
        modifierTaps = taps
        modifierTap = ModifierTapDetector()
        updateEnabled()
    }

    private func updateEnabled() {
        enabled = holdOrQuickEditEnabled || !modifierTaps.isEmpty
        if enabled {
            if !start() { startRetrying() }
        } else {
            stop()
        }
    }

    /// すぐ編集が動いているか。
    var isQuickEditRunning: Bool { isRunning && quickEdit != nil }

    /// パネルが外から閉じられたら、押したままの操作も終える。
    func reset() {
        machine.reset()
    }

    @discardableResult
    private func start() -> Bool {
        if tap != nil { return true }
        guard Permissions.isGranted(.inputMonitoring) else { return false }
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(mask), callback: holdSelectTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            AppLog.error("押したまま選ぶ操作の見張りを始められませんでした（入力監視かアクセシビリティの許可を確認）")
            return false
        }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        retryTimer?.invalidate()
        retryTimer = nil
        AppLog.info("押したまま選ぶ操作の見張りを始めました")
        onStateChange?()
        return true
    }

    private func stop() {
        retryTimer?.invalidate()
        retryTimer = nil
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(tap)
        self.tap = nil
        source = nil
        machine.reset()
        onStateChange?()
    }

    /// 許可が後から出たときに動き出せるよう、ときどき確かめる。
    private func startRetrying() {
        guard retryTimer == nil else { return }
        retryTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.enabled else { return }
                self.start()
            }
        }
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        case .keyDown, .flagsChanged:
            break
        default:
            return Unmanaged.passUnretained(event)
        }
        let modifiers = Modifiers(event.flags)
        let output: HoldSelectMachine.Output
        if type == .keyDown {
            let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
            // 左右の ⇧ を見分ける（NX_DEVICELSHIFTKEYMASK = 0x02、NX_DEVICERSHIFTKEYMASK = 0x04）
            let raw = event.flags.rawValue
            let bothShifts = raw & 0x02 != 0 && raw & 0x04 != 0
            output = machine.keyDown(keyCode, modifiers: modifiers, panelVisible: panel.isVisible, bothShifts: bothShifts)
            modifierTap.keyDown()
            // ⌘C の2回押しは見るだけで、⌘C 自体はそのまま通す。
            if let qe = quickEdit {
                if keyCode == qe.keyCode && modifiers == qe.modifiers {
                    let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
                    if doublePress.press(at: ProcessInfo.processInfo.systemUptime, isRepeat: isRepeat) {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.openQuickEdit() }
                    }
                } else {
                    doublePress.reset()
                }
            }
        } else {
            output = machine.flagsChanged(modifiers)
            if !modifierTaps.isEmpty, let tapped = modifierTap.flagsChanged(modifiers, at: ProcessInfo.processInfo.systemUptime),
               let action = modifierTaps[tapped] {
                DispatchQueue.main.async { action() }
            }
        }
        if let command = output.command {
            // 見張りの中で重い処理をしないよう、次の回で行う。
            DispatchQueue.main.async { [weak self] in self?.perform(command) }
        }
        return output.swallow ? nil : Unmanaged.passUnretained(event)
    }

    /// コピーした中身で編集画面を開く。
    private func openQuickEdit() {
        let front = NSWorkspace.shared.frontmostApplication
        guard let content = EditorContent.fromPasteboard(.general) else { NSSound.beep(); return }
        EditorWindowController.show(content, target: front?.bundleIdentifier == Bundle.main.bundleIdentifier ? nil : front,
                                    services: panel.services)
    }

    private func perform(_ command: HoldSelectMachine.Command) {
        switch command {
        case .open:
            if !panel.isVisible { panel.show() }
            panel.model.setHoldActive(true)
        case .move(let delta):
            if !panel.isVisible { panel.show() }
            panel.model.setHoldActive(true)
            panel.model.moveSelection(by: delta)
        case .paste:
            panel.pasteHoldRelease()
        case .cancel:
            panel.model.setHoldActive(false)
            panel.close()
        case .keepOpen:
            panel.model.setHoldActive(false)
            // 開いたまま残すときは、すぐ文字を打って検索できるようにする
            if panel.isVisible { panel.model.focusToken += 1 }
        case .pasteAs(let action):
            if !panel.isVisible { panel.show() }
            panel.model.setHoldActive(false)
            panel.performHoldAction(action)
        }
    }
}

private func holdSelectTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                                   userInfo: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let controller = Unmanaged<HoldSelectController>.fromOpaque(userInfo).takeUnretainedValue()
    return MainActor.assumeIsolated { controller.handle(type: type, event: event) }
}

extension Modifiers {
    init(_ flags: CGEventFlags) {
        var m: Modifiers = []
        if flags.contains(.maskCommand) { m.insert(.command) }
        if flags.contains(.maskShift) { m.insert(.shift) }
        if flags.contains(.maskAlternate) { m.insert(.option) }
        if flags.contains(.maskControl) { m.insert(.control) }
        self = m
    }
}
