import Foundation

/// Clipy の「スニペット編集」の「エクスポート」で書き出した XML を読む。
///
/// ```xml
/// <folders>
///   <folder>
///     <title>code</title>
///     <snippets>
///       <snippet><title>題名</title><content>本文</content></snippet>
///     </snippets>
///   </folder>
/// </folders>
/// ```
public enum ClipySnippetImport {
    public struct Folder: Equatable, Sendable {
        public var title: String
        public var snippets: [(title: String, content: String)]

        public static func == (a: Folder, b: Folder) -> Bool {
            a.title == b.title && a.snippets.map(\.title) == b.snippets.map(\.title)
                && a.snippets.map(\.content) == b.snippets.map(\.content)
        }
    }

    public enum Failure: Error, Equatable {
        /// XML として読めないか、Clipy の形ではない
        case notClipyXML
    }

    /// Clipy の XML らしいか（中身の頭で見分ける）。
    public static func looksLikeClipy(_ data: Data) -> Bool {
        guard let head = String(data: data.prefix(512), encoding: .utf8) else { return false }
        return head.contains("<folders")
    }

    public static func parse(_ data: Data) throws -> [Folder] {
        guard let doc = try? XMLDocument(data: data), let root = doc.rootElement(), root.name == "folders" else {
            throw Failure.notClipyXML
        }
        return root.elements(forName: "folder").map { folder in
            let title = folder.elements(forName: "title").first?.stringValue ?? ""
            let snippets = (folder.elements(forName: "snippets").first?.elements(forName: "snippet") ?? []).map { s in
                (title: s.elements(forName: "title").first?.stringValue ?? "",
                 content: s.elements(forName: "content").first?.stringValue ?? "")
            }
            return Folder(title: title, snippets: snippets)
        }
    }

    public struct Result: Equatable, Sendable {
        public var folders = 0
        public var snippets = 0
    }

    /// 読んだ中身を足す。同じ名前のフォルダがあれば、その中に足す。同じ題名と本文の項目は足さない。
    @discardableResult
    public static func add(_ folders: [Folder], to store: SnippetStore) throws -> Result {
        var result = Result()
        var existing = try store.folders()
        for f in folders {
            let name = f.title.isEmpty ? "Clipy" : f.title
            let folder: SnippetFolder
            if let found = existing.first(where: { $0.name == name }) {
                folder = found
            } else {
                folder = try store.createFolder(name: name)
                existing.append(folder)
                result.folders += 1
            }
            guard let folderID = folder.id else { continue }
            let present = try store.snippets(folderId: folderID)
            for s in f.snippets where !present.contains(where: { $0.title == s.title && $0.text == s.content }) {
                _ = try store.createText(folderId: folderID, title: s.title, text: s.content)
                result.snippets += 1
            }
        }
        return result
    }
}
