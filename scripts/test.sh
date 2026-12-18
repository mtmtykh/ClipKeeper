#!/bin/zsh
# 自動テスト（保存・検索・設定・キーの重なり）。
set -euo pipefail
cd "$(dirname "$0")/../Packages/ClipKeeperCore"
xcodebuild -scheme ClipKeeperCore-Package -destination 'platform=macOS' test 2>&1 | grep -E "error:|✘|Test run|TEST"
