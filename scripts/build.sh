#!/bin/zsh
# Release で組み立て、/Applications/ClipKeeper.app に置く。
# 権限の許可は「署名」と「置き場所」に結び付くので、いつも同じ場所に置く。
set -euo pipefail
cd "$(dirname "$0")/.."
LOG=build/xcodebuild.log
mkdir -p build
if ! xcodebuild -project ClipKeeper.xcodeproj -scheme ClipKeeper -configuration Release \
  -derivedDataPath build/DerivedData build > "$LOG" 2>&1; then
  grep -E "error:" "$LOG" | head -20
  echo "** BUILD FAILED **（入れ替えていません。記録: $LOG）"
  exit 1
fi
grep -E "BUILD" "$LOG" || true
APP=build/DerivedData/Build/Products/Release/ClipKeeper.app
test -d "$APP"
codesign --verify --strict "$APP"
osascript -e 'quit app "ClipKeeper"' 2>/dev/null || true
sleep 1
rm -rf /Applications/ClipKeeper.app
ditto "$APP" /Applications/ClipKeeper.app
echo "入れました: /Applications/ClipKeeper.app"
