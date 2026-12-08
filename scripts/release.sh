#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export ADZERO_VERSION=${1:?Pass a version such as 1.0.0}
[[ "$ADZERO_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
: "${ADZERO_IDENTITY:?Set the Developer ID Application signing identity}"
: "${ADZERO_NOTARY_PROFILE:?Set the notarytool keychain profile}"
[[ -z "$(git status --porcelain)" ]] || { echo "Commit your changes first."; exit 1; }
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]]
tag="v$ADZERO_VERSION"
folder=".build/release-$ADZERO_VERSION"
swift test
scripts/build-dmg.sh
scripts/prepare-update.sh "$ADZERO_VERSION"
gh release create "$tag" "$folder"/{Ad-Zero.dmg,appcast.xml,SHA256SUMS.txt} \
    --draft --title "Ad Zero $tag" --target "$(git rev-parse HEAD)" --generate-notes
git tag "$tag"
git push origin "refs/tags/$tag"
