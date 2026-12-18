#!/bin/zsh
# 友人に配る dmg を作る（main の枝で実行する）。
# macOS 15.2 以降、Apple silicon と Intel の両方に対応した形で組み立て、
# 説明書と、初期の割り当てのキー早見表（日本語と英語）を入れる。
# 署名はプロジェクトの設定のまま。Developer ID で公証していない場合、受け取った人は最初の 1 回だけ「このまま開く」を押す。
set -euo pipefail
cd "$(dirname "$0")/.."
branch=$(git branch --show-current)
if [[ "$branch" != main && "$branch" != compat/macos15 ]]; then
  echo "main の枝で実行してください（今は $branch）" >&2
  exit 1
fi
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" /dev/stdin <<< "$(xcodebuild -project ClipKeeper.xcodeproj -showBuildSettings 2>/dev/null | awk '/MARKETING_VERSION/{print "<plist><dict><key>CFBundleShortVersionString</key><string>"$3"</string></dict></plist>"; exit}')")
rm -rf build/dist-universal dist/friends
xcodebuild -project ClipKeeper.xcodeproj -scheme ClipKeeper -configuration Release \
  -derivedDataPath build/dist-universal ONLY_ACTIVE_ARCH=NO build > build/dist-universal.log 2>&1 \
  || { echo "組み立てに失敗しました（build/dist-universal.log）" >&2; exit 1; }
app=build/dist-universal/Build/Products/Release/ClipKeeper.app
home="$PWD/build/fresh-home"; rm -rf "$home"; mkdir -p "$home"
mkdir -p dist/friends
cp -R "$app" dist/friends/
ln -s /Applications "dist/friends/アプリケーション Applications"
cp docs/distribution/はじめにお読みください.txt dist/friends/
cp "docs/distribution/Read Me.txt" dist/friends/
# 空のホームで書き出して、自分の設定ではなく初期の割り当てにする
CFFIXED_USER_HOME=$home "$app/Contents/MacOS/ClipKeeper" --export-cheatsheet "$PWD/dist/friends/キー早見表.pdf" -AppleLanguages "(ja)" > /dev/null
CFFIXED_USER_HOME=$home "$app/Contents/MacOS/ClipKeeper" --export-cheatsheet "$PWD/dist/friends/Cheat Sheet.pdf" -AppleLanguages "(en)" > /dev/null
rm -rf "$home"
rm -f "dist/ClipKeeper-$version.dmg"
hdiutil create -volname "ClipKeeper $version" -srcfolder dist/friends -fs HFS+ -format UDZO "dist/ClipKeeper-$version.dmg" > /dev/null
codesign --verify --deep --strict "$app"
echo "作りました: dist/ClipKeeper-$version.dmg（$(lipo -archs "$app/Contents/MacOS/ClipKeeper")）"
