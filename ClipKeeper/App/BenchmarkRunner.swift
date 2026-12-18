import AppKit
import ClipKeeperCore

/// 起動引数 `-benchmark <出力ファイル>` で動く速さの計測。
/// 起動時のメモリ、パネルを開いてから一覧が出るまで、1文字打ってから結果が出るまでを測り、JSON に書いて終わる。
@MainActor
final class BenchmarkRunner {
    private let panel: PanelController
    private let output: URL
    private var results: [String: Any] = [:]

    init(panel: PanelController, output: URL) {
        self.panel = panel
        self.output = output
    }

    func start() {
        results["memoryAtLaunchMB"] = Self.footprintMB()
        results["itemCount"] = (try? panel.services.store.count()) ?? 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.runOpen(round: 0, samples: []) }
    }

    private func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e6 }

    /// パネルを開いてから、一覧の結果が入って描かれるまで。
    private func runOpen(round: Int, samples: [Double]) {
        results["memoryIdleMB"] = results["memoryIdleMB"] ?? Self.footprintMB()
        if round == 6 {
            results["panelOpenMs"] = Self.stats(Array(samples.dropFirst()))
            runSearch(queries: ["会", "議", "a", "会議", "確認お", "クリップボード", "performance", "存在しない文字列"], index: 0, samples: [:])
            return
        }
        panel.close()
        let start = now()
        panel.model.onResultsApplied = { [weak self] in
            guard let self else { return }
            self.panel.model.onResultsApplied = nil
            self.afterRender {
                let elapsed = self.now() - start
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.runOpen(round: round + 1, samples: samples + [elapsed]) }
            }
        }
        panel.show()
    }

    /// 1文字（または語）を入れてから、結果が入って描かれるまで。
    private func runSearch(queries: [String], index: Int, samples: [String: [Double]]) {
        if index == queries.count * 4 {
            var out: [String: Any] = [:]
            for (q, list) in samples { out[q] = Self.stats(Array(list.dropFirst())) }
            results["searchMs"] = out
            results["memoryAfterMB"] = Self.footprintMB()
            finish()
            return
        }
        let q = queries[index % queries.count]
        panel.model.query = ""
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            let start = self.now()
            self.panel.model.onResultsApplied = {
                self.panel.model.onResultsApplied = nil
                self.afterRender {
                    var s = samples
                    s[q, default: []].append(self.now() - start)
                    self.runSearch(queries: queries, index: index + 1, samples: s)
                }
            }
            self.panel.model.query = q
        }
    }

    private func afterRender(_ block: @escaping () -> Void) {
        DispatchQueue.main.async {
            self.panel.panel.contentView?.layoutSubtreeIfNeeded()
            self.panel.panel.displayIfNeeded()
            block()
        }
    }

    private func finish() {
        panel.close()
        if let data = try? JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: output)
        }
        NSApp.terminate(nil)
    }

    static func stats(_ s: [Double]) -> [String: Double] {
        let sorted = s.sorted()
        guard !sorted.isEmpty else { return [:] }
        return ["median": (sorted[sorted.count / 2] * 10).rounded() / 10,
                "max": (sorted.last! * 10).rounded() / 10,
                "min": (sorted.first! * 10).rounded() / 10]
    }

    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        return (Double(info.phys_footprint) / 1_048_576 * 10).rounded() / 10
    }
}
