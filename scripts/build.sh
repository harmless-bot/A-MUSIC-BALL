#!/bin/zsh
set -euo pipefail
project_root="${0:A:h:h}"
cd "$project_root"

swift build -c release --arch arm64 --arch x86_64
bin_path="$(swift build --show-bin-path -c release --arch arm64 --arch x86_64)"

app_path="$project_root/build/Music Ball.app"
rm -rf "$app_path"
mkdir -p "$app_path/Contents/MacOS" "$app_path/Contents/Resources"

cp "$bin_path/MusicBall" "$app_path/Contents/MacOS/MusicBall"
cp Resources/Info.plist "$app_path/Contents/Info.plist"
cp Resources/AppIcon.icns "$app_path/Contents/Resources/AppIcon.icns"
ditto Resources/MediaBridge "$app_path/Contents/Resources/MediaBridge"
cp LICENSE NOTICE AUTHORS.md "$app_path/Contents/Resources/"

version_number="$(cat VERSION | tr -d '[:space:]')"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version_number" "$app_path/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $version_number" "$app_path/Contents/Info.plist"

sign_identity="${CODESIGN_IDENTITY:--}"
codesign --force --timestamp=none --sign "$sign_identity" "$app_path/Contents/Resources/MediaBridge/MediaRemoteAdapter.framework"
codesign --force --timestamp=none --sign "$sign_identity" --entitlements Resources/launch.entitlements "$app_path"
codesign --verify --deep --strict "$app_path"

"$app_path/Contents/MacOS/MusicBall" --self-test

if [[ "${1:-}" == "run" ]]; then
    open "$app_path"
fi
print -r -- "$app_path"
