import Foundation

/// 起動引数で渡す、試験用の指定（`-benchmark <書き出し先>`、`-dataDirectory <場所>`）。
/// macOS は `-名前 値` の起動引数を UserDefaults の一番上の段に入れるので、そこから読む。
enum LaunchOptions {
    /// 速さを測るときの結果の書き出し先。指定がなければ nil。
    static var benchmarkOutput: String? { UserDefaults.standard.string(forKey: "benchmark") }

    /// 速さを測っている最中か（許可を求める画面などを出さない）。
    static var isBenchmark: Bool { benchmarkOutput != nil }

    /// 保存場所の差し替え。指定がなければ nil。
    static var dataDirectory: String? {
        guard let custom = UserDefaults.standard.string(forKey: "dataDirectory"), !custom.isEmpty else { return nil }
        return custom
    }
}
