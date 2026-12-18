# 履歴の暗号化（4.14）の進め方

状態: **入れた（2026-12-17、了承済み）**。`Packages/GRDBCipher` に GRDB 7.12.1 を置き、GRDB の「GRDB+SQLCipher」の注記どおりに SQLCipher.swift（Zetetic 公式、4.22.0）とつないだ。起動時にキーチェーンの鍵で開き、平文の古い履歴は初回に暗号化して移し替える（件数が合うのを確かめてから元を消す）。暗号化しても速さは変わらない（10万件で一覧 12.3 ms、検索 11〜21 ms）。

## 足すもの（確認が要る）

GRDB は標準の SQLite を使うため、SQLCipher を使うには次のどちらかが必要。

1. **GRDB + SQLCipher を一緒に組む**（推奨）: `duckduckgo/GRDB.swift`（GRDB に SQLCipher を組み込んだもの）か、
   GRDB の「SQLCipher を使う」手順どおり、SQLCipher のパッケージ（`sqlcipher/SQLCipher.swift` など）を足して GRDB をそれで組み直す。
2. GRDB を外して SQLCipher を直接使う（手間が大きいので勧めない）。

どちらも「外部の部品を足す」に当たるので、指示書 2 章に従い確認してから入れる。

## 入れたあとの手順

1. 起動時に `DatabaseKey.loadOrCreate()` で鍵を取る（なければ作り、キーチェーンへ）。
2. `Configuration.prepareDatabase { db in try db.usePassphrase(key) }` で開く。
3. 古い平文の DB があれば、移し替える:
   - 平文の DB を開き、`ATTACH DATABASE 'history-enc.sqlite' AS enc KEY "x'…'"`、
     `SELECT sqlcipher_export('enc')`、`DETACH` で暗号化した写しを作る。
   - 写しを開けて件数が合うことを確かめてから、元を `history-plain-backup.sqlite` に名前を変え、写しを `history.sqlite` にする。
   - 確かめたあと、平文の写しを消す（WAL と SHM も）。
4. 移し替えは版の番号とは別に、`PRAGMA cipher_version` があるかと、平文で開けるかで判断する。

## 暗号化しないもの（設定画面の「履歴」ページに書いてある）

- 画像の本体ファイル
- スニペットの書き出しファイル
- iCloud Drive の同期ファイル
