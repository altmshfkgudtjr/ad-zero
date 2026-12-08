#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=${ADZERO_VERSION:-1.0.2}
identity=${ADZERO_IDENTITY:--}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
swift build -c release --arch arm64 -Xlinker -rpath -Xlinker @executable_path/../Frameworks
bin=$(swift build --arch arm64 -c release --show-bin-path)
app=".build/package/Ad Zero.app"
contents="$app/Contents"
rm -rf "$app"
mkdir -p "$contents"/{MacOS,Frameworks,Resources/ko.lproj}
cp "$bin/AdZero" "$contents/MacOS/"
cp Resources/Info.plist "$contents/"
for key in CFBundleVersion CFBundleShortVersionString; do
    plutil -replace "$key" -string "$version" "$contents/Info.plist"
done
cp Resources/AppIcon.icns THIRD_PARTY_NOTICES.md "$contents/Resources/"
framework="$contents/Frameworks/Sparkle.framework"
ditto "$bin/Sparkle.framework" "$framework"
sign() {
    local flags=(--force --sign "$identity" --options runtime)
    if [[ "$identity" != "-" ]]; then flags+=(--timestamp); fi
    codesign "${flags[@]}" "$1"
}
sparkle="$framework/Versions/B"
for service in "$sparkle"/XPCServices/*.xpc; do
    sign "$service"
done
sign "$sparkle/Autoupdate"
sign "$sparkle/Updater.app"
sign "$framework"
sign "$app"
codesign --verify --deep --strict "$app"
