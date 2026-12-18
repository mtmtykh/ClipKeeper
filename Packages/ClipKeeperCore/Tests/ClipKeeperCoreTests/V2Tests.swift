import Foundation
import Testing
@testable import ClipKeeperCore

struct SecretDetectorTests {
    @Test(arguments: [
        ("AIzaSyA1234567890abcdefghijklmnopqrstuv", SecretDetector.Kind.googleAPIKey),
        ("key = sk-proj-abcdefghijklmnopqrstuvwxyz012345", .openAIKey),
        ("sk-ant-api03-abcdefghijklmnopqrstuvwxyz", .anthropicKey),
        ("ghp_abcdefghijklmnopqrstuvwxyz0123456789AB", .githubToken),
        ("AKIAIOSFODNN7EXAMPLE", .awsAccessKey),
        ("xoxb-1234567890-abcdefghij", .slackToken),
        ("-----BEGIN OPENSSH PRIVATE KEY-----\nb3BlbnNzaC1rZXktdjEAAAAA\n-----END OPENSSH PRIVATE KEY-----", .privateKey),
        ("eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U", .jwt),
        ("4111 1111 1111 1111", .cardNumber),
    ])
    func detects(_ pair: (String, SecretDetector.Kind)) {
        #expect(SecretDetector.detect(pair.0) == pair.1)
    }

    @Test(arguments: [
        "The experimental results of neural networks are good.",
        "電話番号は 03-1234-5678 です",
        "1234 5678 9012 3456",            // Luhn に通らない
        "ISBN 978-4-00-000000-0",
        "sk-short",
        "task-management-system-design-document",
        "https://example.com/path?id=AIza",
        "2024-12-17 10:00:00",
        "1111 1111 1111 1111",            // 同じ数字だけ
    ])
    func ignoresOrdinaryText(_ text: String) {
        #expect(SecretDetector.detect(text) == nil)
    }
}

struct DOITests {
    @Test func findsDOIsAndArxiv() {
        let text = "See https://doi.org/10.1038/nature14539. Also arXiv:1706.03762v5 and (doi:10.1103/PhysRevLett.116.061102)."
        #expect(DOI.find(in: text) == [.doi("10.1038/nature14539"), .arxiv("1706.03762"), .doi("10.1103/PhysRevLett.116.061102")])
    }

    @Test func arxivForms() {
        #expect(DOI.find(in: "https://arxiv.org/abs/2401.12345") == [.arxiv("2401.12345")])
        #expect(DOI.find(in: "https://arxiv.org/pdf/2401.12345v2") == [.arxiv("2401.12345")])
        #expect(DOI.find(in: "2401.12345") == [.arxiv("2401.12345")])
        #expect(DOI.find(in: "arXiv:hep-th/9711200") == [.arxiv("hep-th/9711200")])
        #expect(DOI.find(in: "10.48550/arXiv.2401.12345") == [.arxiv("2401.12345")])
        // 印のない数字は文の一部なら拾わない
        #expect(DOI.find(in: "値は 1234.5678 でした").isEmpty)
    }

    @Test func arxivMapsToDataCiteDOI() {
        #expect(DOI.Reference.arxiv("1706.03762").doi == "10.48550/arXiv.1706.03762")
        let r = DOI.bibtexRequest(for: .doi("10.1038/nature14539"))
        #expect(r.url?.absoluteString == "https://doi.org/10.1038/nature14539")
        #expect(r.value(forHTTPHeaderField: "Accept")?.contains("x-bibtex") == true)
    }

    /// doi.org が返す形（2026-12-17 に実際に取ったもの）を整えられる
    @Test func normalizesFetchedBibTeX() throws {
        let crossref = "@article{LeCun_2015, title={Deep learning}, volume={521}, ISSN={1476-4687}, url={http://dx.doi.org/10.1038/nature14539}, DOI={10.1038/nature14539}, number={7553}, journal={Nature}, publisher={Springer Science and Business Media LLC}, author={LeCun, Yann and Bengio, Yoshua and Hinton, Geoffrey}, year={2015}, month=May, pages={436–444} }"
        let datacite = """
        @misc{https://doi.org/10.48550/arxiv.1706.03762,
          doi = {10.48550/ARXIV.1706.03762},
          url = {https://arxiv.org/abs/1706.03762},
          author = {Vaswani, Ashish and Shazeer, Noam and Parmar, Niki},
          title = {Attention Is All You Need},
          publisher = {arXiv},
          year = {2017},
          copyright = {arXiv.org perpetual, non-exclusive license}
        }
        """
        var options = BibTeX.Options()
        options.regenerateKey = true
        let a = try BibTeX.normalize(crossref, options: options)
        let b = try BibTeX.normalize(datacite, options: options)
        #expect(a.hasPrefix("@article{lecun2015"))
        #expect(a.contains("Deep learning"))
        #expect(b.hasPrefix("@misc{vaswani2017"))
        #expect(!b.contains("https://doi.org/10.48550/arxiv.1706.03762,"))
    }

    @Test func markdownLink() {
        #expect(LinkFormat.markdown(url: "https://a.com/x", title: "題名 [1]") == "[題名 \\[1\\]](https://a.com/x)")
        #expect(LinkFormat.markdown(url: "https://a.com/(x)", title: "T") == "[T](https://a.com/(x%29)")
        #expect(LinkFormat.markdown(url: "https://a.com", title: nil) == "<https://a.com>")
    }

    @Test func v2KeysDoNotConflict() {
        let kb = KeyBindings.defaults
        #expect(kb.conflicts().isEmpty)
        #expect(kb[.pasteBibFromDOI] != nil && kb[.pasteMarkdownLink] != nil && kb[.pasteImageText] != nil)
    }
}
