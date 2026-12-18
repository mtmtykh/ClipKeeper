import AppKit
import ClipKeeperCore

/// ⌃⌘C: NSColorSampler で画面の色を取り、決めた形式でコピーして履歴に入れる。
@MainActor
enum ColorPickerService {
    private static var sampler: NSColorSampler?

    static func pick(services: AppServices) {
        let sampler = NSColorSampler()
        self.sampler = sampler
        sampler.show { color in
            MainActor.assumeIsolated {
                Self.sampler = nil
                guard let color, let srgb = color.usingColorSpace(.sRGB) else { return }
                let rgba = ColorParser.RGBA(r: Double(srgb.redComponent), g: Double(srgb.greenComponent),
                                            b: Double(srgb.blueComponent), a: Double(srgb.alphaComponent))
                deliver(rgba.formatted(services.settings.editor.colorFormat), services: services)
            }
        }
    }

    private static func deliver(_ text: String, services: AppServices) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.declareTypes([.string, PasteboardReader.ownMarkerType], owner: nil)
        pb.setString(text, forType: .string)
        pb.setData(Data(), forType: PasteboardReader.ownMarkerType)
        services.monitor.skipCurrentChange()
        do {
            try services.store.record(.color(text), source: SourceApp(bundleID: Bundle.main.bundleIdentifier, name: String(localized: "色のスポイト")),
                                      temporary: services.settings.history.temporaryMode)
            services.onHistoryChanged?()
        } catch {
            AppLog.error("色の記録に失敗: \(error)")
        }
        Toast.show(String(localized: "\(text) をコピーしました"), kind: .success)
    }
}
