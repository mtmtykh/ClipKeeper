#!/bin/zsh
# 10万件の試験データを作り、データベースの速さと、アプリの中の速さを測る。
# 普段の履歴には触れない（試験用の置き場所を使う）。
set -euo pipefail
cd "$(dirname "$0")/.."
DATA=${1:-/tmp/ClipKeeperBench}
COUNT=${2:-100000}
APP=${APP:-/Applications/ClipKeeper.app}
(cd Packages/ClipKeeperCore && swift build -c release --product ClipKeeperBench >/dev/null)
echo "== データベースの速さ =="
Packages/ClipKeeperCore/.build/release/ClipKeeperBench "$DATA" "$COUNT"
echo "== アプリの中の速さ =="
OUT="$DATA/app-benchmark.json"
rm -f "$OUT"
"$APP/Contents/MacOS/ClipKeeper" -dataDirectory "$DATA" -benchmark "$OUT"
cat "$OUT"
