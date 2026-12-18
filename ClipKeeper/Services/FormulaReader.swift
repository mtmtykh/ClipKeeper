import AppKit
import ClipKeeperCore

/// 数式の画像を、設定した方法で読む。Gemini や模型でだめなときは、この Mac の画像処理で読む。
enum FormulaReader {
    struct Outcome {
        var result: MathRecognizer.Result?
        /// 切り替えたときなどの一言
        var note: String?
    }

    @MainActor
    static func read(_ image: CGImage, settingsStore: SettingsStore) async -> Outcome {
        let settings = settingsStore.settings.academic
        switch settings.formulaEngine {
        case .gemini:
            // Gemini は試験の画像 80 枚で実質すべて正解（画像処理の「自信あり」でも 2 割近く外れる）ので、すべての式を Gemini で読む。
            // 使えないときは、この Mac の中の読み方（画像処理＋模型）で読む。
            guard let key = SecretStore.get(SecretStore.geminiAccount), !key.isEmpty else {
                return await onDevice(image, note: String(localized: "Gemini のキーがないので、この Mac で読みました"))
            }
            guard let png = ImageEditing.encode(image, format: .png, quality: 1) else { return await onDevice(image, note: nil) }
            do {
                let r = try await GeminiFormula.recognizeRobust(png: png, apiKey: key, models: GeminiFormula.modelChain(primary: settings.geminiModel))
                GeminiUsage.increment()
                let count = GeminiUsage.today
                if r.log.count > 1 { AppLog.info("Gemini: \(r.log.joined(separator: " → "))") }
                if r.retired.contains(settings.geminiModel) {
                    // 選んだモデルの提供が終わっていたら、読めたモデルに設定を替える（毎回の遠回りをなくす）
                    AppLog.info("Gemini の \(settings.geminiModel) は使えなくなっていたので、\(r.model) に替えました")
                    settingsStore.settings.academic.geminiModel = r.model
                }
                let via = r.model == settings.geminiModel ? "" : String(localized: "（混雑のため \(r.model) で）")
                return Outcome(result: .init(latex: r.latex, unicode: MathSymbols.toUnicode(r.latex), confidence: 1),
                               note: String(localized: "Gemini で読みました\(via)（今日 \(count) 回目）"))
            } catch let f as GeminiFormula.RobustFailure {
                AppLog.error("Gemini で読めませんでした: \(f.log.joined(separator: " → "))")
                let note = f.quota ? String(localized: "Gemini の回数の上限に達したので、この Mac で読みました")
                    : GeminiFormula.isFatal(f.last) ? String(localized: "Gemini のキーが使えないので、この Mac で読みました")
                    : String(localized: "Gemini が混雑しているので、この Mac で読みました")
                return await onDevice(image, note: note)
            } catch {
                AppLog.error("Gemini で読めませんでした: \(error)")
                return await onDevice(image, note: String(localized: "Gemini で読めなかったので、この Mac で読みました"))
            }
        case .localModel:
            // 画像処理で自信をもって読めた式（単純な式）はそのまま使い、自信がないときだけ模型に回す。
            // 試験の画像 140 枚では、この組み合わせが最もよく当たった（画像処理だけ 96、模型だけ 95、組み合わせ 99）。
            let own = await local(image)
            if let own, own.confidence >= modelThreshold { return Outcome(result: own) }
            guard let model = FormulaModel.shared else {
                // 模型を入れていない Mac（配った先など）では、毎回は知らせない。最初の 1 回だけ。
                guard LocalRecords().firstTime(.didNoteMissingFormulaModel) else { return Outcome(result: own) }
                return Outcome(result: own, note: String(localized: "学習済みモデルが入っていないので、画像処理で読みました（この知らせは今回だけです）"))
            }
            if let latex = await model.recognize(image) {
                return Outcome(result: .init(latex: latex, unicode: MathSymbols.toUnicode(latex), confidence: 1),
                               note: String(localized: "学習済みモデルで読みました"))
            }
            return Outcome(result: own, note: String(localized: "学習済みモデルで読めなかったので、画像処理で読みました"))
        case .local:
            return Outcome(result: await local(image))
        }
    }

    /// この Mac の中だけで読む（画像処理で自信がなければ模型）。
    @MainActor
    static func onDevice(_ image: CGImage, note: String?) async -> Outcome {
        let own = await local(image)
        if let own, own.confidence >= modelThreshold { return Outcome(result: own, note: note) }
        if let model = FormulaModel.shared, let latex = await model.recognize(image) {
            return Outcome(result: .init(latex: latex, unicode: MathSymbols.toUnicode(latex), confidence: 1), note: note)
        }
        return Outcome(result: own, note: note)
    }

    /// 画像処理の自信がこれ以上なら、模型を使わない
    static let modelThreshold = 0.94

    static func local(_ image: CGImage) async -> MathRecognizer.Result? {
        await Task.detached(priority: .userInitiated) { MathRecognizer.recognize(image) }.value
    }
}
