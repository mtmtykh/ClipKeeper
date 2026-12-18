import Foundation
import ClipKeeperCore

// 使い方: ClipKeeperBench <データの置き場所> [件数]
// 試験データを作り、データベースの速さを測る。置き場所はアプリの -dataDirectory にそのまま渡せる。

let args = CommandLine.arguments
guard args.count >= 2 else {
    print("使い方: ClipKeeperBench <データの置き場所> [件数=100000]")
    exit(1)
}
let dir = URL(fileURLWithPath: args[1], isDirectory: true)
let count = args.count >= 3 ? Int(args[2]) ?? 100_000 : 100_000

func ms(_ seconds: Double) -> String { String(format: "%.1f ms", seconds * 1000) }
func measure(_ block: () throws -> Void) rethrows -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    try block()
    return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
}

let fm = FileManager.default
try? fm.removeItem(at: dir)
try fm.createDirectory(at: dir, withIntermediateDirectories: true)

// アプリが試験データを消さないよう、期間と件数を無制限にした設定を置く。
var settings = AppSettings()
settings.history.retention = .forever
settings.history.imageRetentionSameAsText = true
settings.history.maxItems = 0
try SettingsIO.save(settings, to: dir.appendingPathComponent("settings.json"))

let db = try AppDatabase.open(at: dir.appendingPathComponent("history.sqlite"))
let store = ClipStore(database: db, imagesDirectory: dir.appendingPathComponent("Images"))

var generator = TestDataGenerator(count: count)
let seedTime = try measure {
    try generator.populate(store) { done in
        if done % 20_000 == 0 { print("  \(done) 件…") }
    }
}
print("試験データ \(count) 件の作成: \(String(format: "%.1f s", seedTime))")

// 1回目は温まっていないので捨て、5回の中央値を出す。
func median(_ label: String, _ block: () throws -> Void) rethrows {
    try block()
    var samples: [Double] = []
    for _ in 0..<5 { samples.append(try measure(block)) }
    samples.sort()
    print(String(format: "%-28@ %@", label as NSString, ms(samples[2]) as NSString))
}

let page = 60
try median("一覧の先頭\(page)件") { _ = try store.summaries(filter: ClipFilter(), limit: page) }
try median("一覧の5ページ目") { _ = try store.summaries(filter: ClipFilter(), limit: page, offset: page * 4) }
for q in ["会", "a", "会議", "zz", "確認お", "クリップボード", "performance", "存在しない文字列", "会議 資料", "#99999"] {
    var hits = 0
    try median("検索「\(q)」") { hits = try store.summaries(filter: ClipFilter(query: q), limit: page).count }
    print("    → \(hits) 件（上限 \(page)）")
}
print("件数: \(try store.count())")
let dbSize = (try? fm.attributesOfItem(atPath: dir.appendingPathComponent("history.sqlite").path)[.size] as? NSNumber)?.int64Value ?? 0
print("データベースの大きさ: \(ByteCountFormatter.string(fromByteCount: dbSize, countStyle: .file))")
