import Foundation

/// スニペットの編集画面の左の一覧（フォルダの下に項目が並ぶ）。
/// 画面では1本の平らな一覧として並べ、ドラッグで動かしたときの行き先をここで決める。
public struct SnippetOutline: Equatable, Sendable {
    public enum Node: Hashable, Sendable {
        case folder(Int64)
        case snippet(Int64)
    }

    public struct Row: Equatable, Identifiable, Sendable {
        public var node: Node
        /// 項目の行なら、入っているフォルダ。
        public var folderID: Int64
        public var id: Node { node }
    }

    /// フォルダと、その中の項目（並び順のとおり）。
    public struct Group: Equatable, Sendable {
        public var folderID: Int64
        public var snippetIDs: [Int64]
        public init(folderID: Int64, snippetIDs: [Int64]) {
            self.folderID = folderID
            self.snippetIDs = snippetIDs
        }
    }

    public private(set) var groups: [Group]

    public init(groups: [Group]) {
        self.groups = groups
    }

    /// 画面に並べる行。閉じているフォルダの中の項目は出さない。
    public func rows(expanded: Set<Int64>) -> [Row] {
        groups.flatMap { g -> [Row] in
            [Row(node: .folder(g.folderID), folderID: g.folderID)]
                + (expanded.contains(g.folderID) ? g.snippetIDs.map { Row(node: .snippet($0), folderID: g.folderID) } : [])
        }
    }

    public func folder(of snippetID: Int64) -> Int64? {
        groups.first { $0.snippetIDs.contains(snippetID) }?.folderID
    }

    /// ドラッグで動かした結果。変わったところだけを保存すればよい。
    public struct MoveResult: Equatable, Sendable {
        /// 新しいフォルダの並び（フォルダを動かしたときだけ）。
        public var folderOrder: [Int64]?
        /// 中身が変わったフォルダと、その新しい項目の並び。
        public var snippetOrders: [Int64: [Int64]] = [:]
        /// ほかのフォルダへ移った項目と、移った先。
        public var movedToFolder: [Int64: Int64] = [:]
    }

    /// 画面の行 `rows(expanded:)` の `offsets` を、`destination` の位置（その行の前）へ動かす。
    /// 項目は、行き先のすぐ上にあるフォルダへ入る。フォルダは、フォルダどうしの順番だけを変える。
    /// 動かせないとき（項目を一番上のフォルダより上へ動かしたなど）は nil。
    public mutating func move(_ offsets: IndexSet, to destination: Int, expanded: Set<Int64>) -> MoveResult? {
        let rows = rows(expanded: expanded)
        let moving = offsets.map { rows[$0] }
        guard !moving.isEmpty else { return nil }
        let folders = moving.compactMap { if case .folder(let id) = $0.node { return id } else { return nil } }
        let snippets = moving.compactMap { if case .snippet(let id) = $0.node { return id } else { return nil } }
        // フォルダと項目をまとめて動かすのは、行き先が決められないので受け付けない
        guard folders.isEmpty || snippets.isEmpty else { return nil }

        if !folders.isEmpty {
            // 行き先より上にあるフォルダの数（動かすものは除く）で、新しい位置を決める
            let before = rows[..<min(destination, rows.count)].filter {
                if case .folder(let id) = $0.node { return !folders.contains(id) } else { return false }
            }.count
            var order = groups.map(\.folderID).filter { !folders.contains($0) }
            order.insert(contentsOf: folders, at: min(before, order.count))
            guard order != groups.map(\.folderID) else { return nil }
            let byID = Dictionary(uniqueKeysWithValues: groups.map { ($0.folderID, $0) })
            groups = order.compactMap { byID[$0] }
            return MoveResult(folderOrder: order)
        }

        // 項目: 行き先のすぐ上の行が入っているフォルダへ入れる
        guard destination > 0 else { return nil }
        let above = rows[destination - 1]
        let target = above.folderID
        // 行き先のフォルダの中で、何番目に入れるか（行き先より上にある、そのフォルダの項目の数。動かすものは除く）
        let index: Int
        if case .folder = above.node, !expanded.contains(target) {
            // 閉じたフォルダの上に落としたときは、そのフォルダの最後に入れる
            index = Int.max
        } else {
            index = rows[..<destination].filter {
                if case .snippet(let id) = $0.node { return $0.folderID == target && !snippets.contains(id) } else { return false }
            }.count
        }
        var result = MoveResult()
        let sources = Set(snippets.compactMap(folder(of:)))
        for i in groups.indices where sources.contains(groups[i].folderID) || groups[i].folderID == target {
            groups[i].snippetIDs.removeAll { snippets.contains($0) }
        }
        guard let t = groups.firstIndex(where: { $0.folderID == target }) else { return nil }
        groups[t].snippetIDs.insert(contentsOf: snippets, at: min(index, groups[t].snippetIDs.count))
        for g in groups where sources.contains(g.folderID) || g.folderID == target {
            result.snippetOrders[g.folderID] = g.snippetIDs
        }
        for (id, from) in zip(snippets, snippets.map { rowsFolder(rows, $0) }) where from != target {
            result.movedToFolder[id] = target
        }
        return result
    }

    private func rowsFolder(_ rows: [Row], _ snippetID: Int64) -> Int64? {
        rows.first { $0.node == .snippet(snippetID) }?.folderID
    }
}
