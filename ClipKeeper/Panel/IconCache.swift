import AppKit

/// アプリのアイコンと縮小画像の置き場（必要になったときだけ作る）。
@MainActor
enum IconCache {
    private static var appIcons: [String: NSImage] = [:]
    private static let thumbnails = NSCache<NSNumber, NSImage>()

    static func appIcon(bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let cached = appIcons[bundleID] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 32, height: 32)
        appIcons[bundleID] = icon
        return icon
    }

    static func thumbnail(id: Int64, data: Data?) -> NSImage? {
        if let cached = thumbnails.object(forKey: NSNumber(value: id)) { return cached }
        guard let data, let image = NSImage(data: data) else { return nil }
        thumbnails.setObject(image, forKey: NSNumber(value: id))
        return image
    }
}
