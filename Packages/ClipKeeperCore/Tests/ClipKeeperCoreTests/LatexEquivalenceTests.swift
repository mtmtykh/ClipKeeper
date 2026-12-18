import Testing
@testable import ClipKeeperCore

struct LatexEquivalenceTests {
    @Test func normBars() {
        #expect(LatexEquivalence.same(#"\|x\|_2\leq 1"#, #"||x||_2 \leq 1"#))
        #expect(LatexEquivalence.same(#"\lVert x \rVert"#, #"\|x\|"#))
    }
    @Test func scriptOrder() {
        #expect(LatexEquivalence.same(#"x^{(i)}_j"#, #"x_j^{(i)}"#))
        #expect(LatexEquivalence.same(#"x^{(i)}_j"#, #"x_{j}^{(i)}"#))
        #expect(LatexEquivalence.same(#"\sum^{n}_{k=1} a_k"#, #"\sum_{k=1}^{n} a_k"#))
    }
    @Test func spacingAndRelations() {
        #expect(LatexEquivalence.same(#"\mathcal{L}(\theta)=-\log p(y|x;\theta)"#, #"\mathcal{L}(\theta) = -\log p(y \mid x;\theta)"#))
        #expect(LatexEquivalence.same(#"a\,b"#, "ab"))
    }
    @Test func differentStaysDifferent() {
        #expect(!LatexEquivalence.same(#"x^2_j"#, #"x_2^j"#))
        #expect(!LatexEquivalence.same(#"\frac{1}{2}"#, #"\frac{2}{1}"#))
        #expect(!LatexEquivalence.same(#"a+b"#, #"a-b"#))
    }
}
