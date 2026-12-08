"""Verify a locally signed Ad Zero release before publishing its GitHub draft."""

import argparse
import hashlib
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
from xml.etree import ElementTree

PUBLIC_KEY = "F5lJr1lGTM6+25IJ/W+lPrDaOrSNM0pV+8DoDf9G8IE="
BUNDLE_ID = "io.github.altmshfkgudtjr.AdZero"
RELEASES = "https://github.com/altmshfkgudtjr/ad-zero/releases"
SPARKLE = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"


def require(condition, reason):
    if not condition:
        raise SystemExit(reason)


def verify_signature(path, signature, length):
    # CryptoKit accepts the same raw Ed25519 public key embedded in Info.plist.
    subprocess.run(
        ["swift", "-", PUBLIC_KEY, str(path), signature, str(length)],
        input="""
import CryptoKit
import Foundation
let args = CommandLine.arguments
let key = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: args[1])!)
let data = try Data(contentsOf: URL(fileURLWithPath: args[2]), options: .mappedIfSafe)
guard let signature = Data(base64Encoded: args[3]),
      let length = Int(args[4]), length >= 0, length <= data.count,
      key.isValidSignature(signature, for: data.prefix(length)) else {
    print("Invalid Ed25519 signature for \\(args[2])")
    exit(1)
}
""",
        text=True,
        check=True,
    )


def verify_assets(folder, tag):
    dmg = folder / "Ad-Zero.dmg"
    feed = folder / "appcast.xml"
    checksums = (folder / "SHA256SUMS.txt").read_text().splitlines()
    for path in (dmg, feed):
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        require(f"{digest}  {path.name}" in checksums, f"Bad checksum for {path.name}")

    # Sparkle appends a signature comment after the signed XML bytes.
    xml = feed.read_bytes()
    trailer = re.search(
        rb"<!-- sparkle-signatures:\s+edSignature: (\S+)\s+length: (\d+)\s+-->\s*\Z", xml
    )
    require(trailer and int(trailer[2]) == trailer.start(), "Invalid appcast signature trailer")
    verify_signature(feed, trailer[1].decode(), trailer.start())
    items = ElementTree.fromstring(xml).findall("./channel/item")
    require(len(items) == 1, "Expected one update in appcast.xml")
    item = items[0]
    for field in ("version", "shortVersionString"):
        require(item.findtext(SPARKLE + field) == tag[1:], f"Invalid sparkle:{field}")
    enclosure = item.find("enclosure")
    require(enclosure is not None, "Missing update enclosure")
    url = f"{RELEASES}/download/{tag}/{dmg.name}"
    require(enclosure.get("url") == url, f"Expected download URL {url}")
    size = dmg.stat().st_size
    require(enclosure.get("length") == str(size), "Incorrect disk image size")
    verify_signature(dmg, enclosure.attrib[SPARKLE + "edSignature"], size)
    return dmg


def verify_app(mount, version):
    apps = list(mount.glob("*.app"))
    require(len(apps) == 1 and not apps[0].is_symlink(), "Expected one application")
    app = apps[0]
    requirement = (
        f'=identifier "{BUNDLE_ID}" and anchor apple generic '
        'and certificate 1[field.1.2.840.113635.100.6.2.6] exists '
        'and certificate leaf[field.1.2.840.113635.100.6.1.13] exists '
        'and certificate leaf[subject.OU] = "BZ7UZQF453"'
    )
    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    subprocess.run(["codesign", "--verify", "-R", requirement, app], check=True)
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    expected = {
        "CFBundleIdentifier": BUNDLE_ID,
        "CFBundleVersion": version,
        "CFBundleShortVersionString": version,
        "SUPublicEDKey": PUBLIC_KEY,
        "SUFeedURL": f"{RELEASES}/latest/download/appcast.xml",
    }
    for field, value in expected.items():
        require(info.get(field) == value, f"Incorrect {field} in app bundle")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag")
    parser.add_argument("folder", type=Path)
    args = parser.parse_args()
    require(re.fullmatch(r"v\d+\.\d+\.\d+", args.tag), "Expected a stable version tag")
    image = verify_assets(args.folder, args.tag)
    with tempfile.TemporaryDirectory() as mount:
        subprocess.run(
            ["hdiutil", "attach", image, "-mountpoint", mount, "-readonly", "-nobrowse"],
            check=True,
        )
        try:
            verify_app(Path(mount), args.tag[1:])
        finally:
            subprocess.run(["hdiutil", "detach", mount], check=True)
    print(f"Verified Ad Zero {args.tag}")


if __name__ == "__main__":
    main()
