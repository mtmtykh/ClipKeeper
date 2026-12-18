import Foundation

/// Gemini API で数式の画像を LaTeX にする（設定でオンにしたときだけ。画像が Google に送られる）。
public enum GeminiFormula {
    public enum Failure: Error, Equatable {
        case noKey
        case quota(String)
        case http(Int, String)
        case empty
    }

    public static let endpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta/")!

    public static let prompt = """
    This image contains a mathematical formula. Transcribe it as LaTeX math (no surrounding $ or \\[ \\], no explanation, no code fences). \
    Use standard commands such as \\frac, \\sqrt, \\sum, \\int, \\alpha. Output only the LaTeX.
    """

    /// 要求の中身（試験しやすいよう分けてある）。
    public static func requestBody(png: Data) -> Data {
        let body: [String: Any] = [
            "contents": [[
                "parts": [
                    ["text": prompt],
                    ["inline_data": ["mime_type": "image/png", "data": png.base64EncodedString()]],
                ],
            ]],
            "generationConfig": ["temperature": 0, "maxOutputTokens": 1024],
        ]
        return try! JSONSerialization.data(withJSONObject: body)
    }

    /// 応答から LaTeX を取り出し、囲みやコードの印を外す。
    public static func parseResponse(_ data: Data) throws -> String {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else { throw Failure.empty }
        let text = parts.compactMap { $0["text"] as? String }.joined()
        let cleaned = clean(text)
        guard !cleaned.isEmpty else { throw Failure.empty }
        return cleaned
    }

    public static func clean(_ text: String) -> String {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("```") {
            t = t.components(separatedBy: "\n").dropFirst().joined(separator: "\n")
            if let r = t.range(of: "```", options: .backwards) { t = String(t[..<r.lowerBound]) }
        }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        t = MathSymbols.stripMathDelimiters(t)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func recognize(png: Data, apiKey: String, model: String, session: URLSession = .shared) async throws -> String {
        guard !apiKey.isEmpty else { throw Failure.noKey }
        let url = endpoint.appendingPathComponent("models/\(model):generateContent")
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = requestBody(png: png)
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let message = errorMessage(data)
            if status == 429 { throw Failure.quota(message) }
            throw Failure.http(status, message)
        }
        return try parseResponse(data)
    }

    /// 画像を入力にできるモデルの名前を取る（generateContent が使えるもの）。
    // MARK: - 混雑や回数の上限に備えて、待って送り直し、だめならほかのモデルに替える

    /// 送り直せば通るかもしれない失敗か（混雑、サーバーの一時的な誤り、時間切れ、通信の切断）。
    public static func isTransient(_ error: Error) -> Bool {
        if case Failure.http(let status, _) = error { return [408, 500, 502, 503, 504].contains(status) }
        if let e = error as? URLError {
            return [.timedOut, .networkConnectionLost, .cannotConnectToHost, .notConnectedToInternet, .dnsLookupFailed].contains(e.code)
        }
        return false
    }

    /// ほかのモデルに替えても通らない失敗か（キーが違う、権限がない）。
    public static func isFatal(_ error: Error) -> Bool {
        if case Failure.noKey = error { return true }
        if case Failure.http(let status, let message) = error {
            return status == 401 || status == 403 || (status == 400 && message.localizedCaseInsensitiveContains("API key"))
        }
        return false
    }

    public struct RobustResult: Equatable, Sendable {
        public var latex: String
        /// 読めたモデル
        public var model: String
        /// 提供が終わっている（404）と分かったモデル
        public var retired: [String] = []
        /// 試したことの記録（例: "gemini-2.5-flash: 503", "gemini-flash-lite-latest: ok"）
        public var log: [String]
    }

    public struct RobustFailure: Error, Sendable {
        public var last: Error
        public var log: [String]
        /// 回数の上限で止まったか
        public var quota: Bool
    }

    /// 選んだモデルを先に、替えのモデルを後ろに並べる（重なりは除く）。
    public static func modelChain(primary: String) -> [String] {
        var seen = Set<String>()
        return ([primary] + fallbackModels).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// 混雑しにくく回数の多いものから
    public static let fallbackModels = ["gemini-flash-lite-latest", "gemini-flash-latest"]

    /// 混雑なら待って送り直し（delays の分だけ）、回数の上限や見つからないモデルなら次のモデルへ。deadline 秒を過ぎたら諦める。
    public static func recognizeRobust(png: Data, apiKey: String, models: [String], delays: [Double] = [1.5, 4],
                                       deadline: TimeInterval = 40, session: URLSession = .shared,
                                       sleep: @Sendable (Double) async -> Void = { try? await Task.sleep(nanoseconds: UInt64($0 * 1e9)) }) async throws -> RobustResult {
        let start = Date()
        var log: [String] = []
        var last: Error = Failure.empty
        var hitQuota = false
        var retired: [String] = []
        for model in models {
            var attempt = 0
            while true {
                if Date().timeIntervalSince(start) > deadline {
                    log.append("時間切れ")
                    throw RobustFailure(last: last, log: log, quota: hitQuota)
                }
                do {
                    let latex = try await recognize(png: png, apiKey: apiKey, model: model, session: session)
                    log.append("\(model): ok")
                    return RobustResult(latex: latex, model: model, retired: retired, log: log)
                } catch {
                    last = error
                    log.append("\(model): \(describe(error))")
                    if isFatal(error) { throw RobustFailure(last: error, log: log, quota: false) }
                    if case Failure.quota = error { hitQuota = true; break }
                    if case Failure.http(404, _) = error { retired.append(model); break }
                    if isTransient(error), attempt < delays.count {
                        await sleep(delays[attempt])
                        attempt += 1
                        continue
                    }
                    break
                }
            }
        }
        throw RobustFailure(last: last, log: log, quota: hitQuota)
    }

    public static func describe(_ error: Error) -> String {
        switch error {
        case Failure.http(let status, let message): return "\(status) \(message.prefix(80))"
        case Failure.quota: return "429 回数の上限"
        case Failure.empty: return "空の応答"
        case Failure.noKey: return "キーなし"
        case let e as URLError: return "通信 \(e.code.rawValue)"
        default: return "\(error)"
        }
    }

    public static func listModels(apiKey: String, session: URLSession = .shared) async throws -> [String] {
        var comps = URLComponents(url: endpoint.appendingPathComponent("models"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "pageSize", value: "200")]
        var request = URLRequest(url: comps.url!, timeoutInterval: 20)
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Failure.http(status, errorMessage(data)) }
        return parseModelList(data)
    }

    public static func parseModelList(_ data: Data) -> [String] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = json["models"] as? [[String: Any]] else { return [] }
        return models.compactMap { m -> String? in
            guard let name = m["name"] as? String,
                  let methods = m["supportedGenerationMethods"] as? [String], methods.contains("generateContent") else { return nil }
            let short = name.hasPrefix("models/") ? String(name.dropFirst(7)) : name
            // 画像を読めないもの（埋め込み、音声だけなど）を除く
            guard short.hasPrefix("gemini"), !short.contains("embedding"), !short.contains("tts"), !short.contains("audio") else { return nil }
            return short
        }
    }

    static func errorMessage(_ data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let err = json["error"] as? [String: Any], let msg = err["message"] as? String { return msg }
        return String(decoding: data.prefix(300), as: UTF8.self)
    }
}
