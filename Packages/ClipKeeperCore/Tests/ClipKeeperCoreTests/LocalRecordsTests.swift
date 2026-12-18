import Foundation
import Testing
@testable import ClipKeeperCore

@Suite struct LocalRecordsTests {
    /// 試験ごとに空の記録を使う。
    func fresh() -> (LocalRecords, UserDefaults) {
        let name = "ClipKeeperTests.LocalRecords.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return (LocalRecords(defaults: d), d)
    }

    @Test func firstTimeOnlyOnce() {
        let (r, _) = fresh()
        #expect(r.firstTime(.didNoteMissingFormulaModel))
        #expect(!r.firstTime(.didNoteMissingFormulaModel))
        #expect(r.isSet(.didNoteMissingFormulaModel))
        // ほかの印には響かない
        #expect(r.firstTime(.didExplainAccessibility))
    }

    @Test func counterStopsAtLimit() {
        let (r, _) = fresh()
        #expect(r.incrementIfBelow(.officeFormulaHintCount, limit: 3))
        #expect(r.incrementIfBelow(.officeFormulaHintCount, limit: 3))
        #expect(r.incrementIfBelow(.officeFormulaHintCount, limit: 3))
        #expect(!r.incrementIfBelow(.officeFormulaHintCount, limit: 3))
        #expect(r.count(.officeFormulaHintCount) == 3)
    }

    @Test func textRoundTrips() {
        let (r, _) = fresh()
        #expect(r.string(.panelLastOrigin) == nil)
        r.set(.panelLastOrigin, "{120, 340}")
        #expect(r.string(.panelLastOrigin) == "{120, 340}")
    }

    /// 以前の版が書いた記録を、そのまま読めること（キーの名前を変えていない）。
    @Test func keepsKeyNamesFromEarlierVersions() {
        let (r, d) = fresh()
        d.set(true, forKey: "didExplainInputMonitoring")
        d.set(true, forKey: "hideInputMonitoringBanner")
        d.set(2, forKey: "officeFormulaHintCount")
        d.set("{1, 2}", forKey: "panelLastOrigin")
        #expect(r.isSet(.didExplainInputMonitoring))
        #expect(r.isSet(.hideInputMonitoringBanner))
        #expect(r.count(.officeFormulaHintCount) == 2)
        #expect(r.string(.panelLastOrigin) == "{1, 2}")
        let pacific = TimeZone(identifier: "America/Los_Angeles")!
        let date = ISO8601DateFormatter().date(from: "2026-12-18T10:00:00Z")!  // 太平洋時間では 12/18 2:00
        d.set(5, forKey: "geminiUsage-2026-12-18")
        #expect(r.dailyCount("geminiUsage", on: date, timeZone: pacific) == 5)
    }

    @Test func dailyCountResetsAtMidnightInGivenTimeZone() {
        let (r, _) = fresh()
        let pacific = TimeZone(identifier: "America/Los_Angeles")!
        let f = ISO8601DateFormatter()
        let before = f.date(from: "2026-12-18T07:59:00Z")!  // 太平洋時間 12/17 23:59
        let after = f.date(from: "2026-12-18T08:01:00Z")!   // 太平洋時間 12/18 0:01
        r.incrementDaily("geminiUsage", on: before, timeZone: pacific)
        r.incrementDaily("geminiUsage", on: before, timeZone: pacific)
        #expect(r.dailyCount("geminiUsage", on: before, timeZone: pacific) == 2)
        #expect(r.dailyCount("geminiUsage", on: after, timeZone: pacific) == 0)
    }
}
