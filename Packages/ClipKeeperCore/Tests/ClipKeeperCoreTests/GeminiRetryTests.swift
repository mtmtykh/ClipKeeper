import Foundation
import Testing
@testable import ClipKeeperCore

/// Gemini のサーバーの代わりに、決めた順で応答を返す。
final class FakeGemini: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var responses: [(Int, String)] = []
    nonisolated(unsafe) static var requested: [String] = []
    static let lock = NSLock()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock()
        Self.requested.append(request.url?.lastPathComponent ?? "")
        let (status, body) = Self.responses.isEmpty ? (500, "{}") : Self.responses.removeFirst()
        Self.lock.unlock()
        let resp = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}

    static func session(_ responses: [(Int, String)]) -> URLSession {
        lock.lock(); self.responses = responses; requested = []; lock.unlock()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FakeGemini.self]
        return URLSession(configuration: config)
    }
}

@Suite(.serialized) struct GeminiRetryTests {
    static let ok = #"{"candidates":[{"content":{"parts":[{"text":"x^2"}]}}]}"#
    static let busy = #"{"error":{"code":503,"message":"The model is overloaded. Please try again later."}}"#
    static let quota = #"{"error":{"code":429,"message":"Resource has been exhausted"}}"#
    static let badKey = #"{"error":{"code":400,"message":"API key not valid. Please pass a valid API key."}}"#
    let noSleep: @Sendable (Double) async -> Void = { _ in }

    @Test func retriesSameModelWhenBusy() async throws {
        let s = FakeGemini.session([(503, Self.busy), (503, Self.busy), (200, Self.ok)])
        let r = try await GeminiFormula.recognizeRobust(png: Data([1]), apiKey: "k", models: ["a", "b"], session: s, sleep: noSleep)
        #expect(r.latex == "x^2" && r.model == "a")
        #expect(FakeGemini.requested == ["a:generateContent", "a:generateContent", "a:generateContent"])
    }

    @Test func switchesModelAfterRetriesRunOut() async throws {
        let s = FakeGemini.session([(503, Self.busy), (503, Self.busy), (503, Self.busy), (200, Self.ok)])
        let r = try await GeminiFormula.recognizeRobust(png: Data([1]), apiKey: "k", models: ["a", "b"], session: s, sleep: noSleep)
        #expect(r.model == "b")
        #expect(r.log.count == 4)
    }

    @Test func quotaGoesStraightToNextModel() async throws {
        let s = FakeGemini.session([(429, Self.quota), (200, Self.ok)])
        let r = try await GeminiFormula.recognizeRobust(png: Data([1]), apiKey: "k", models: ["a", "b"], session: s, sleep: noSleep)
        #expect(r.model == "b")
        #expect(FakeGemini.requested == ["a:generateContent", "b:generateContent"])
    }

    @Test func badKeyStopsAtOnce() async throws {
        let s = FakeGemini.session([(400, Self.badKey), (200, Self.ok)])
        await #expect(throws: GeminiFormula.RobustFailure.self) {
            _ = try await GeminiFormula.recognizeRobust(png: Data([1]), apiKey: "k", models: ["a", "b"], session: s, sleep: noSleep)
        }
        #expect(FakeGemini.requested.count == 1)
    }

    @Test func allQuotaReportsQuota() async throws {
        let s = FakeGemini.session([(429, Self.quota), (429, Self.quota)])
        do {
            _ = try await GeminiFormula.recognizeRobust(png: Data([1]), apiKey: "k", models: ["a", "b"], session: s, sleep: noSleep)
            Issue.record("通ってしまった")
        } catch let f as GeminiFormula.RobustFailure {
            #expect(f.quota)
        }
    }

    @Test func retiredModelIsReported() async throws {
        let gone = #"{"error":{"code":404,"message":"This model models/a is no longer available to new users."}}"#
        let s = FakeGemini.session([(404, gone), (200, Self.ok)])
        let r = try await GeminiFormula.recognizeRobust(png: Data([1]), apiKey: "k", models: ["a", "b"], session: s, sleep: noSleep)
        #expect(r.model == "b" && r.retired == ["a"])
    }

    @Test func modelChainPutsChosenFirstWithoutDuplicates() {
        #expect(GeminiFormula.modelChain(primary: "gemini-2.5-flash") == ["gemini-2.5-flash", "gemini-flash-lite-latest", "gemini-flash-latest"])
        #expect(GeminiFormula.modelChain(primary: "gemini-flash-lite-latest") == ["gemini-flash-lite-latest", "gemini-flash-latest"])
    }
}
