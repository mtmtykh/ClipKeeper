import Foundation
import Testing
@testable import ClipKeeperCore

@Suite struct SettingsTests {
    @Test func defaultsMatchSpec() {
        let s = AppSettings()
        #expect(s.history.retention == .month)
        #expect(s.history.maxItems == 1000)
        #expect(s.general.panelPosition == .cursor)
        #expect(s.keyBindings[.openPanel] == Shortcut(keyCode: KeyCodes.v, modifiers: [.command, .shift]))
        #expect(s.exclusions.ignoreMarkedContent)
        #expect(s.general.multiPasteSeparator == "\n")
        #expect(s.kindFilterKeys == KindFilterKeys())
    }

    @Test func stage1FileGainsNewDefaults() throws {
        // 第1段階の設定ファイル（区切りや種類のキーがない）も読める
        let json = #"{"version":1,"general":{"pollingInterval":0.3},"keyBindings":{"map":{"openPanel":{"keyCode":11,"modifiers":3}}}}"#
        let s = try SettingsIO.decode(Data(json.utf8))
        #expect(s.general.pollingInterval == 0.3)
        #expect(s.general.multiPasteSeparator == "\n")
        #expect(s.keyBindings[.holdSelectReverse] == Shortcut(keyCode: KeyCodes.up, modifiers: [.command, .shift]))
        #expect(s.keyBindings[.openPanel] == Shortcut(keyCode: KeyCodes.b, modifiers: [.command, .shift]))
    }

    @Test func roundTrip() throws {
        var s = AppSettings()
        s.general.pollingInterval = 0.35
        s.history.maxItems = 0
        s.history.imageRetentionSameAsText = false
        s.history.imageRetention = .week
        s.keyBindings[.openPanel] = Shortcut(keyCode: KeyCodes.b, modifiers: [.control, .option])
        s.keyBindings[.paste] = nil
        s.exclusions.apps.append(ExcludedApp(bundleID: "a.b", name: "AB"))
        let decoded = try SettingsIO.decode(try SettingsIO.encode(s))
        #expect(decoded == s)
        #expect(decoded.keyBindings[.paste] == nil)
    }

    @Test func missingKeysFallBackToDefaults() throws {
        let json = #"{"version":1,"general":{"showDockIcon":true},"keyBindings":{"map":{"pin":null}}}"#
        let s = try SettingsIO.decode(Data(json.utf8))
        #expect(s.general.showDockIcon)
        #expect(s.general.pollingInterval == 0.4)
        #expect(s.history.maxItems == 1000)
        #expect(s.keyBindings[.pin] == nil)
        #expect(s.keyBindings[.edit] == Shortcut(keyCode: KeyCodes.e, modifiers: [.command]))
    }

    @Test func newerVersionIsRejected() {
        #expect(throws: SettingsIO.Failure.newerVersion(99)) {
            try SettingsIO.decode(Data(#"{"version":99}"#.utf8))
        }
    }

    @Test func brokenFileIsBackedUpAndDefaultsUsed() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ck-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("settings.json")
        try Data("{こわれている".utf8).write(to: url)
        #expect(SettingsIO.load(from: url) == AppSettings())
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(files.contains { $0.hasPrefix("settings.json.broken-") })
    }

    @Test func saveAndLoad() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ck-\(UUID().uuidString)/settings.json")
        var s = AppSettings()
        s.general.appearance = .dark
        try SettingsIO.save(s, to: url)
        #expect(SettingsIO.load(from: url) == s)
    }

    @Test func retentionPolicy() {
        var h = HistorySettings()
        #expect(h.policy == RetentionPolicy(textMaxAge: 30 * 86_400, imageMaxAge: 30 * 86_400, maxItems: 1000))
        h.retention = .forever
        h.maxItems = 0
        h.imageRetentionSameAsText = false
        h.imageRetention = .day
        #expect(h.policy == RetentionPolicy(textMaxAge: nil, imageMaxAge: 86_400, maxItems: nil))
    }
}
