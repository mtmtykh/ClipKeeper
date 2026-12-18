import Testing
import CoreGraphics
@testable import ClipKeeperCore

struct LayoutTextTests {
    /// 本文の行（左端 0.03、右端 0.97、高さ 0.03）。
    func line(_ text: String, top: CGFloat, x: CGFloat = 0.03, right: CGFloat = 0.97, h: CGFloat = 0.03) -> OCRLine {
        OCRLine(text: text, box: CGRect(x: x, y: top - h, width: right - x, height: h))
    }

    /// 送ってもらった画像と同じ並び: 見出し、小見出し、字下げした段落2つ。
    @Test func headingSubheadingAndIndentedParagraphs() {
        let lines = [
            line("2.6 結果・摩擦係数と幾何学的形状が拘束状態に与える影響", top: 0.97, right: 0.95, h: 0.045),
            line("力-変位曲線による変形モードの検証", top: 0.88, right: 0.40),
            line("無次元化した力-変位曲線を用いて、3モードを実験、数値シミュ", top: 0.82, x: 0.06),
            line("レーション、理論のそれぞれで比較する。摩擦係数を 0.20", top: 0.76),
            line("としたシミュレーション結果は、実験と定量的に一致する。", top: 0.70, right: 0.78),
            line("Folding モードでは、インデンタに働く力とシェル先端の反力の", top: 0.64, x: 0.06),
            line("比が静止摩擦条件を満たす限り接触点は固定される。", top: 0.58, right: 0.70),
        ]
        let text = LayoutText.compose(lines)
        #expect(text == """
        2.6 結果・摩擦係数と幾何学的形状が拘束状態に与える影響
        力-変位曲線による変形モードの検証
        無次元化した力-変位曲線を用いて、3モードを実験、数値シミュレーション、理論のそれぞれで比較する。摩擦係数を 0.20 としたシミュレーション結果は、実験と定量的に一致する。
        Folding モードでは、インデンタに働く力とシェル先端の反力の比が静止摩擦条件を満たす限り接触点は固定される。
        """)
    }

    /// 数式の前後で切れ端に分かれた行は、左から順に1行にまとめる。
    @Test func piecesOnSameRowAreMerged() {
        let lines = [
            OCRLine(text: "では Pinning、", box: CGRect(x: 0.5, y: 0.9, width: 0.3, height: 0.03)),
            OCRLine(text: "(0.742π, 0.150π)", box: CGRect(x: 0.03, y: 0.901, width: 0.4, height: 0.03)),
        ]
        #expect(LayoutText.compose(lines) == "(0.742π, 0.150π) では Pinning、")
    }

    @Test func englishWrappedLinesJoinWithSpaceAndHyphen() {
        let lines = [
            line("The shell folds when the fric-", top: 0.9),
            line("tion ratio exceeds the static limit and", top: 0.85),
            line("slides afterwards.", top: 0.80, right: 0.4),
        ]
        #expect(LayoutText.compose(lines) == "The shell folds when the friction ratio exceeds the static limit and slides afterwards.")
    }

    @Test func wideGapStartsNewParagraph() {
        let lines = [
            line("一つ目の段落の文がここまで続いて右端まで届いている", top: 0.9),
            line("二つ目の段落は広く空いたあとに始まり右端まで届いている", top: 0.78),
            line("そのまま続く行も右端まで届いていて同じ段落になる", top: 0.735),
        ]
        let parts = LayoutText.compose(lines).components(separatedBy: "\n")
        #expect(parts.count == 2)
    }

    @Test func noSpaceAfterJapanesePunctuationBeforeEnglish() {
        let lines = [
            line("明確な滑りは観察されない（図2.3(b)）。", top: 0.9),
            line("Unfolding モードでは、力がほぼ一定値に漸近する。", top: 0.85, right: 0.6),
        ]
        #expect(LayoutText.compose(lines) == "明確な滑りは観察されない（図2.3(b)）。Unfolding モードでは、力がほぼ一定値に漸近する。")
    }

    @Test func emptyInput() {
        #expect(LayoutText.compose([]) == "")
    }
}
