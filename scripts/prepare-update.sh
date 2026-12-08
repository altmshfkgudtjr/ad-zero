#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:?Pass a version such as 1.0.0}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
folder=".build/release-$version"
mkdir -p "$folder"
cp Ad-Zero.dmg "$folder/"
tools=.build/artifacts/sparkle/Sparkle/bin
account=io.github.altmshfkgudtjr.AdZero
signature=$("$tools/sign_update" --account "$account" "$folder/Ad-Zero.dmg")
cat > "$folder/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Ad Zero</title>
    <item>
      <title>Ad Zero $version</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$version</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/altmshfkgudtjr/ad-zero/releases/download/v$version/Ad-Zero.dmg" type="application/octet-stream" $signature />
    </item>
  </channel>
</rss>
XML
"$tools/sign_update" --account "$account" "$folder/appcast.xml"
(
    cd "$folder"
    shasum -a 256 Ad-Zero.dmg appcast.xml > SHA256SUMS.txt
)
python3 scripts/verify-release.py "v$version" "$folder"
