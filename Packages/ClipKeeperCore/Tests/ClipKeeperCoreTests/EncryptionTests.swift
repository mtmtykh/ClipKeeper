import Foundation
import GRDB
import Testing
@testable import ClipKeeperCore

@Suite struct EncryptionTests {
    let key = Data((0..<32).map { UInt8($0 * 7 % 256) })

    func tempURL() -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ck-enc-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.sqlite")
    }

    @Test func newDatabaseIsEncrypted() throws {
        let url = tempURL()
        do {
            let db = try AppDatabase.open(at: url, key: key)
            let store = ClipStore(database: db, imagesDirectory: url.deletingLastPathComponent())
            _ = try store.record(.text("秘密の文"), source: nil)
        }
        #expect(DatabaseEncryption.state(at: url) == .encrypted)
        let bytes = try Data(contentsOf: url)
        #expect(bytes.range(of: Data("秘密の文".utf8)) == nil)
        // 正しい鍵なら読める
        let again = ClipStore(database: try AppDatabase.open(at: url, key: key), imagesDirectory: url.deletingLastPathComponent())
        #expect(try again.count() == 1)
        // 違う鍵では開けない
        var wrong = key; wrong[0] ^= 0xFF
        #expect(throws: (any Error).self) { _ = try AppDatabase.open(at: url, key: wrong) }
    }

    @Test func plaintextIsMigratedWithSearch() throws {
        let url = tempURL()
        do {
            let store = ClipStore(database: try AppDatabase.open(at: url), imagesDirectory: url.deletingLastPathComponent())
            for i in 0..<50 { _ = try store.record(.text("会議の資料 \(i)"), source: nil) }
            try store.setPinned(true, ids: [1])
        }
        #expect(DatabaseEncryption.state(at: url) == .plaintext)
        let store = ClipStore(database: try AppDatabase.open(at: url, key: key), imagesDirectory: url.deletingLastPathComponent())
        #expect(DatabaseEncryption.state(at: url) == .encrypted)
        #expect(try store.count() == 50)
        #expect(try store.summaries(filter: ClipFilter(query: "会議の資料"), limit: 100).count == 50)
        #expect(try store.summaries(filter: ClipFilter(query: "会"), limit: 100).count == 50)
        #expect(!FileManager.default.fileExists(atPath: url.path + ".encrypting"))
        // 版の番号も保たれ、もう一度開いても移し替えない
        _ = try AppDatabase.open(at: url, key: key)
        #expect(DatabaseEncryption.state(at: url) == .encrypted)
    }
}
