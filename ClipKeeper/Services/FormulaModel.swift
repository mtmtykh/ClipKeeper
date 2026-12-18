import Foundation
import CoreGraphics
import ClipKeeperCore

/// この Mac の中で動く、数式を読む学習済みの模型（pix2tex を Core ML にしたもの）。入っていれば使う。
/// 置き場所: ~/Library/Application Support/ClipKeeper/Models/Formula/
final class FormulaModel: @unchecked Sendable {
    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClipKeeper/Models/Formula", isDirectory: true)
    }

    static var isInstalled: Bool { FormulaModelRunner.isInstalled(at: directory) }

    /// 初めて使うときに読み込む（数百ミリ秒かかるので、使わない人には負担をかけない）。
    static let shared: FormulaModel? = load()

    private let runner: FormulaModelRunner

    private init(runner: FormulaModelRunner) { self.runner = runner }

    static func load() -> FormulaModel? {
        guard isInstalled else { return nil }
        do {
            let start = Date()
            let model = FormulaModel(runner: try FormulaModelRunner(directory: directory))
            AppLog.info("数式の模型を読み込みました（\(Int(Date().timeIntervalSince(start) * 1000)) ms）")
            return model
        } catch {
            AppLog.error("数式の模型を読み込めませんでした: \(error)")
            return nil
        }
    }

    func recognize(_ image: CGImage) async -> String? {
        let runner = runner
        return await Task.detached(priority: .userInitiated) {
            do { return try runner.recognize(image) } catch {
                AppLog.error("数式の模型で読めませんでした: \(error)")
                return nil
            }
        }.value
    }
}
