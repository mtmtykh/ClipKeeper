import Foundation
import GRDB

/// SQLite のデータベース。版の番号は GRDB の移行（migration）の名前で持つ。
public final class AppDatabase: @unchecked Sendable {
    public let writer: any DatabaseWriter

    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    /// ファイルのデータベースを開く（WAL で読みと書きを並行させる）。
    /// key を渡すと SQLCipher で暗号化して開く（32 バイトの鍵）。平文の古いファイルがあれば先に暗号化して移し替える。
    public static func open(at url: URL, key: Data? = nil) throws -> AppDatabase {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let key { try DatabaseEncryption.migrateIfNeeded(at: url, key: key) }
        var config = Configuration()
        config.prepareDatabase { db in
            if let key { try db.usePassphrase(DatabaseEncryption.rawKey(key)) }
            try db.execute(sql: "PRAGMA synchronous = NORMAL")
        }
        let pool = try DatabasePool(path: url.path, configuration: config)
        return try AppDatabase(pool)
    }

    /// テスト用のメモリ上のデータベース。
    public static func inMemory() throws -> AppDatabase {
        try AppDatabase(DatabaseQueue())
    }

    /// 現在の保存の形の版。
    public static let schemaVersion = 6

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.execute(sql: """
                CREATE TABLE clip (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    kind TEXT NOT NULL,
                    text TEXT NOT NULL DEFAULT '',
                    searchText TEXT NOT NULL DEFAULT '',
                    richData BLOB,
                    richType TEXT,
                    contentHash TEXT NOT NULL,
                    charCount INTEGER NOT NULL DEFAULT 0,
                    sourceBundleID TEXT,
                    sourceName TEXT,
                    createdAt DOUBLE NOT NULL,
                    updatedAt DOUBLE NOT NULL,
                    isPinned INTEGER NOT NULL DEFAULT 0,
                    pinOrder INTEGER,
                    imagePath TEXT,
                    thumbnail BLOB,
                    imageWidth INTEGER,
                    imageHeight INTEGER,
                    fileSize INTEGER,
                    isTemporary INTEGER NOT NULL DEFAULT 0
                );
                CREATE UNIQUE INDEX clip_hash ON clip(contentHash, isTemporary);
                CREATE INDEX clip_recent ON clip(isTemporary, updatedAt DESC, id DESC);
                CREATE INDEX clip_pinned ON clip(isPinned, pinOrder);
                CREATE INDEX clip_source ON clip(sourceBundleID);

                CREATE VIRTUAL TABLE clip_fts USING fts5(
                    searchText,
                    content='clip',
                    content_rowid='id',
                    tokenize='trigram case_sensitive 0'
                );
                CREATE TRIGGER clip_fts_ai AFTER INSERT ON clip BEGIN
                    INSERT INTO clip_fts(rowid, searchText) VALUES (new.id, new.searchText);
                END;
                CREATE TRIGGER clip_fts_ad AFTER DELETE ON clip BEGIN
                    INSERT INTO clip_fts(clip_fts, rowid, searchText) VALUES ('delete', old.id, old.searchText);
                END;
                CREATE TRIGGER clip_fts_au AFTER UPDATE OF searchText ON clip BEGIN
                    INSERT INTO clip_fts(clip_fts, rowid, searchText) VALUES ('delete', old.id, old.searchText);
                    INSERT INTO clip_fts(rowid, searchText) VALUES (new.id, new.searchText);
                END;

                CREATE TABLE snippet_folder (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    name TEXT NOT NULL,
                    sortOrder INTEGER NOT NULL DEFAULT 0,
                    createdAt DOUBLE NOT NULL
                );
                CREATE TABLE snippet (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    folderId INTEGER REFERENCES snippet_folder(id) ON DELETE CASCADE,
                    title TEXT NOT NULL DEFAULT '',
                    kind TEXT NOT NULL,
                    text TEXT NOT NULL DEFAULT '',
                    imagePath TEXT,
                    sortOrder INTEGER NOT NULL DEFAULT 0,
                    createdAt DOUBLE NOT NULL,
                    updatedAt DOUBLE NOT NULL
                );
                CREATE TABLE ocr_result (
                    clipId INTEGER PRIMARY KEY REFERENCES clip(id) ON DELETE CASCADE,
                    text TEXT NOT NULL,
                    recognizedAt DOUBLE NOT NULL,
                    level TEXT
                );
                """)
        }
        // v2: コピー元のアプリの一覧を索引だけで数えられるようにする。
        migrator.registerMigration("v2") { db in
            try db.execute(sql: """
                DROP INDEX IF EXISTS clip_source;
                CREATE INDEX clip_source2 ON clip(isTemporary, sourceBundleID, sourceName);
                """)
        }
        // v3: スニペットの同期のため、固有の番号と、消したものの記録を持つ。
        migrator.registerMigration("v3") { db in
            try db.execute(sql: """
                ALTER TABLE snippet_folder ADD COLUMN uuid TEXT;
                ALTER TABLE snippet_folder ADD COLUMN updatedAt DOUBLE NOT NULL DEFAULT 0;
                ALTER TABLE snippet ADD COLUMN uuid TEXT;
                UPDATE snippet_folder SET uuid = lower(hex(randomblob(16))) WHERE uuid IS NULL;
                UPDATE snippet SET uuid = lower(hex(randomblob(16))) WHERE uuid IS NULL;
                CREATE UNIQUE INDEX snippet_folder_uuid ON snippet_folder(uuid);
                CREATE UNIQUE INDEX snippet_uuid ON snippet(uuid);
                CREATE INDEX snippet_folder_order ON snippet(folderId, sortOrder);
                CREATE TABLE sync_tombstone (
                    uuid TEXT PRIMARY KEY,
                    entity TEXT NOT NULL,
                    deletedAt DOUBLE NOT NULL
                );
                """)
        }
        // v4: URL のページの題名・説明・アイコン。
        migrator.registerMigration("v4") { db in
            try db.execute(sql: """
                CREATE TABLE url_meta (
                    clipId INTEGER PRIMARY KEY REFERENCES clip(id) ON DELETE CASCADE,
                    title TEXT,
                    summary TEXT,
                    icon BLOB,
                    fetchedAt DOUBLE NOT NULL,
                    failed INTEGER NOT NULL DEFAULT 0
                );
                """)
        }
        // v5: 自動整形や数式の読み取りの、変換前の文（Raw）。
        migrator.registerMigration("v5") { db in
            try db.execute(sql: """
                CREATE TABLE clip_raw (
                    clipId INTEGER PRIMARY KEY REFERENCES clip(id) ON DELETE CASCADE,
                    rawText TEXT NOT NULL
                );
                """)
        }
        migrator.registerMigration("v6") { db in
            // 読み取った数式の2つの形。貼るときに、貼り先のアプリに合うほうを使う。
            try db.execute(sql: """
                CREATE TABLE clip_formula (
                    clipId INTEGER PRIMARY KEY REFERENCES clip(id) ON DELETE CASCADE,
                    latex TEXT NOT NULL,
                    unicode TEXT NOT NULL
                );
                """)
        }
        return migrator
    }
}
