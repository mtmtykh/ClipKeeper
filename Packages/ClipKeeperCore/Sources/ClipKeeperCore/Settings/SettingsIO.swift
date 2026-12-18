import Foundation

/// 設定の読み書き。足りない項目は初期値で補い、壊れたファイルは退避して初期値で始める。
public enum SettingsIO {
    public enum Failure: Error, Equatable {
        case notAnObject
        case newerVersion(Int)
    }

    public static func encode(_ settings: AppSettings) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(settings)
    }

    /// JSON から読む。初期値の上に読み込んだ値を重ねるので、古い版のファイルでも読める。
    public static func decode(_ data: Data) throws -> AppSettings {
        guard let loaded = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure.notAnObject
        }
        let version = loaded["version"] as? Int ?? 1
        if version > AppSettings.currentVersion { throw Failure.newerVersion(version) }
        let migrated = migrate(loaded, from: version)
        let defaults = try JSONSerialization.jsonObject(with: encode(AppSettings())) as! [String: Any]
        let merged = merge(defaults, migrated)
        let mergedData = try JSONSerialization.data(withJSONObject: merged)
        var settings = try JSONDecoder().decode(AppSettings.self, from: mergedData)
        settings.version = AppSettings.currentVersion
        return settings
    }

    /// 古い版の形を今の形へ直す。版が上がったらここに足す。
    static func migrate(_ dict: [String: Any], from version: Int) -> [String: Any] {
        var d = dict
        if version < 2 { d = migrateKeyLayout2(d) }
        if version < 3 { d = migrateDigits3(d) }
        return d
    }

    /// 版 2: パネルの ⌃ のキーを、押したまま選ぶ途中のキーと同じ文字にそろえた（1 つの文字に 1 つの意味）。
    /// 前の初期値のままの割り当てだけを新しい初期値に替え、自分で変えた割り当ては残す。
    static let keyLayout2Changes: [(action: ActionID, oldKey: Int)] = [
        (.pasteBibFromDOI, KeyCodes.d), (.pasteLaTeX, KeyCodes.t), (.pasteCite, KeyCodes.k),
        (.pastePunctuation, KeyCodes.j), (.pastePDFRepaired, KeyCodes.p),
    ]

    /// 版 3: 数字で検索できるよう、上から n 番目を貼るキーを 1〜9 から ⌘1〜⌘9 にした。
    /// 前の初期値（修飾キーなし）のままのときだけ替える。
    static func migrateDigits3(_ dict: [String: Any]) -> [String: Any] {
        guard var bindings = dict["keyBindings"] as? [String: Any], var map = bindings["map"] as? [String: Any],
              let current = map[ActionID.pasteNth.rawValue] as? [String: Any],
              current["keyCode"] as? Int == Shortcut.digitsKeyCode, (current["modifiers"] as? Int ?? 0) == 0 else { return dict }
        var updated = current
        updated["modifiers"] = Int(Modifiers.command.rawValue)
        map[ActionID.pasteNth.rawValue] = updated
        bindings["map"] = map
        var d = dict
        d["keyBindings"] = bindings
        return d
    }

    static func migrateKeyLayout2(_ dict: [String: Any]) -> [String: Any] {
        guard var bindings = dict["keyBindings"] as? [String: Any], var map = bindings["map"] as? [String: Any] else { return dict }
        let control = Int(Modifiers.control.rawValue)
        for change in keyLayout2Changes {
            guard let current = map[change.action.rawValue] as? [String: Any],
                  current["keyCode"] as? Int == change.oldKey, current["modifiers"] as? Int == control,
                  current["doublePress"] as? Bool ?? false == false,
                  let new = change.action.defaultShortcut else { continue }
            map[change.action.rawValue] = ["keyCode": new.keyCode, "modifiers": Int(new.modifiers.rawValue), "doublePress": false]
        }
        bindings["map"] = map
        var d = dict
        d["keyBindings"] = bindings
        return d
    }

    static func merge(_ base: Any, _ override: Any) -> Any {
        guard let b = base as? [String: Any], let o = override as? [String: Any] else { return override }
        var result = b
        for (key, value) in o {
            result[key] = b[key].map { merge($0, value) } ?? value
        }
        return result
    }

    /// ファイルから読む。ないときは初期値。読めないときは `.broken` を付けて退避し、初期値を返す。
    public static func load(from url: URL) -> AppSettings {
        guard let data = try? Data(contentsOf: url) else { return AppSettings() }
        do {
            return try decode(data)
        } catch {
            let backup = url.appendingPathExtension("broken-\(Int(Date().timeIntervalSince1970))")
            try? FileManager.default.moveItem(at: url, to: backup)
            return AppSettings()
        }
    }

    public static func save(_ settings: AppSettings, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encode(settings).write(to: url, options: .atomic)
    }
}
