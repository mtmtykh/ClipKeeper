import Foundation
import GRDB

/// 履歴の項目の種類。
public enum ClipKind: String, Codable, CaseIterable, Sendable, Hashable, DatabaseValueConvertible {
    case text
    case image
    case url
    case file
    case color
}

/// コピー元のアプリ。
public struct SourceApp: Equatable, Sendable {
    public var bundleID: String?
    public var name: String?

    public init(bundleID: String?, name: String?) {
        self.bundleID = bundleID
        self.name = name
    }
}
