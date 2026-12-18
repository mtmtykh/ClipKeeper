import Foundation
import Testing
@testable import ClipKeeperCore

struct FormulaRuleTests {
    @Test func outputFollowsTargetApp() {
        var s = AcademicSettings()
        s.formulaOutput = .latex
        s.formulaDelimiter = .inline
        #expect(s.formulaOutput(forTarget: "com.tinyspeck.slackmacgap") == .unicode)
        #expect(s.formulaOutput(forTarget: "com.example.unknown") == .latex)
        #expect(s.formulaOutput(forTarget: nil) == .latex)
        #expect(s.formulaText(latex: "\\sigma^2", unicode: "σ²", forTarget: "jp.naver.line.mac") == "σ²")
        #expect(s.formulaText(latex: "\\sigma^2", unicode: "σ²", forTarget: "com.microsoft.VSCode") == "$\\sigma^2$")
        s.formulaOutput = .unicode
        #expect(s.formulaText(latex: "\\sigma^2", unicode: "σ²", forTarget: "com.example.unknown") == "σ²")
        #expect(s.formulaOutput(forTarget: "TeXShop") == .latex)
    }

    @Test func rulesSurviveSettingsRoundTrip() throws {
        var settings = AppSettings()
        settings.academic.formulaAppRules = [FormulaAppRule(bundleID: "com.example.app", name: "例", output: .unicode)]
        let back = try SettingsIO.decode(SettingsIO.encode(settings))
        #expect(back.academic.formulaAppRules == settings.academic.formulaAppRules)
    }

    @Test func oldSettingsGetDefaultRules() throws {
        // 規則の欄がない古い設定を読むと、初期の一覧になる
        var dict = try JSONSerialization.jsonObject(with: SettingsIO.encode(AppSettings())) as! [String: Any]
        var academic = dict["academic"] as! [String: Any]
        academic.removeValue(forKey: "formulaAppRules")
        dict["academic"] = academic
        let back = try SettingsIO.decode(JSONSerialization.data(withJSONObject: dict))
        #expect(back.academic.formulaAppRules == FormulaAppRule.defaults)
    }

    @Test func storeKeepsBothFormsAndDeletesWithItem() throws {
        let (store, _) = try makeStore()
        let r = try store.record(.text("\\frac{a}{b}"), source: SourceApp(bundleID: nil, name: nil), temporary: false)
        let other = try store.record(.text("ふつうの文"), source: SourceApp(bundleID: nil, name: nil), temporary: false)
        try store.saveFormula(clipID: r.id, latex: "\\frac{a}{b}", unicode: "a/b")
        let got = try store.formulas(clipIDs: [r.id, other.id])
        #expect(got[r.id] == ClipStore.Formula(latex: "\\frac{a}{b}", unicode: "a/b"))
        #expect(got[other.id] == nil)
        try store.delete(ids: [r.id])
        #expect(try store.formulas(clipIDs: [r.id]).isEmpty)
    }
}
