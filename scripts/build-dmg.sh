#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh
uvx --from dmgbuild==1.6.5 dmgbuild -s scripts/dmg.py "Ad Zero" .build/Ad-Zero.dmg
if [[ -n "${ADZERO_IDENTITY:-}" ]]; then
    codesign --force --timestamp --sign "$ADZERO_IDENTITY" .build/Ad-Zero.dmg
fi
if [[ -n "${ADZERO_NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit .build/Ad-Zero.dmg --keychain-profile "$ADZERO_NOTARY_PROFILE" --wait
    xcrun stapler staple .build/Ad-Zero.dmg
fi
hdiutil verify .build/Ad-Zero.dmg
mv -f .build/Ad-Zero.dmg Ad-Zero.dmg
