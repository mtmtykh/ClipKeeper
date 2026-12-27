# 履歴の暗号化（4.14）の進め方

状態: **導入済み**（2026-12-17、了承済み）。`Packages/GRDBCipher` に GRDB 7.12.1 を置き、GRDB の「GRDB+SQLCipher」の注記どおりに SQLCipher.swift（Zetetic 公式、4.22.0）とつないだ。

起動時にキーチェーンの鍵でデータベースを開く。平文の古い履歴は初回に暗号化して移し替え、件数が合うことを確かめてから元を消す。暗号化しても速さは変わらない（10万件で一覧 12.3 ms、検索 11〜21 ms）。

## 追加するもの

GRDB は標準の SQLite を使うため、SQLCipher を使うには次のどちらかが必要になる。

1. GRDB と SQLCipher を一緒にビルドする（推奨）。`duckduckgo/GRDB.swift`（GRDB に SQLCipher を組み込んだもの）を使うか、GRDB の「SQLCipher を使う」手順どおりに SQLCipher のパッケージ（`sqlcipher/SQLCipher.swift` など）を足し、それを使って GRDB をビルドし直す。
2. GRDB を外して SQLCipher を直接使う（手間が大きいので勧めない）。

どちらも「外部の部品を足す」に当たるので、指示書 2 章に従い、確認を取ってから入れる。

## 入れたあとの手順

1. 起動時に `DatabaseKey.loadOrCreate()` で鍵を取り出す。鍵がなければ作り、キーチェーンに置く。
2. `Configuration.prepareDatabase { db in try db.usePassphrase(key) }` でデータベースを開く。
3. 古い平文の DB があれば、次のように移し替える。
   - 平文の DB を開き、`ATTACH DATABASE 'history-enc.sqlite' AS enc KEY "x'…'"`、`SELECT sqlcipher_export('enc')`、`DETACH` を実行して、暗号化したコピーを作る。
   - コピーを開いて件数が合うことを確かめてから、元の DB の名前を `history-plain-backup.sqlite` に、コピーの名前を `history.sqlite` に変える。
   - 確かめたあと、平文のバックアップを WAL と SHM も含めて消す。
4. 移し替えるかどうかは、バージョン番号とは別に、`PRAGMA cipher_version` があるかと、平文で開けるかで判断する。

## 暗号化しないもの

次のものは暗号化しない。設定画面の「履歴」ページにも書いてある。

- 画像の本体ファイル
- スニペットの書き出しファイル
- iCloud Drive の同期ファイル
