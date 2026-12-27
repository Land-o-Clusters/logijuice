#!/bin/bash
# Builds the release zip: tests, then scripts/build-app.sh, then dist/LogiJuice-<version>.zip and its SHA-256.
# Publishes nothing. Releases are ad-hoc signed until the owner settles who signs (see docs/status/LAWS.md).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export LOGIJUICE_VERSION="${LOGIJUICE_VERSION:-0.1.3}"
export LOGIJUICE_BUILD_NUMBER="${LOGIJUICE_BUILD_NUMBER:-4}"
ZIP="$ROOT/dist/LogiJuice-$LOGIJUICE_VERSION.zip"

verify_zip() {
  /usr/bin/python3 - "$1" <<'PY'
import os
import sys
import zipfile

name = os.path.basename(os.environ["HOME"].rstrip("/"))
if not name:
    sys.exit("Cannot determine home folder name")
needles = (os.fsencode(name).lower(), b"/users/")
hits = [0, 0]
with zipfile.ZipFile(sys.argv[1]) as archive:
    entries = archive.infolist()
    for entry in entries:
        # Binary debug records can contain NULs. Never print matching bytes.
        data = archive.read(entry).lower()
        path = entry.filename.encode().lower()
        for i, needle in enumerate(needles):
            if needle in data or needle in path:
                hits[i] += 1
print(f"Scanned {len(entries)} entries: home name in {hits[0]}, /Users/ in {hits[1]}")
if any(hits):
    sys.exit("Local path in release archive; refusing to release.")
PY
}

if [[ ${1:-} == --verify-zip ]]; then
  verify_zip "${2:?expected archive path}"
  exit 0
fi

swift test
scripts/build-app.sh

codesign --verify --deep --strict dist/LogiJuice.app
rm -f "$ZIP"
# ditto keeps the bundle's symlinks, extended attributes and signature intact (plain zip doesn't).
stage="$(mktemp -d dist/.release.XXXXXX)"
trap 'rm -f "$stage/package.zip"; rmdir "$stage"' EXIT
ditto -c -k --keepParent dist/LogiJuice.app "$stage/package.zip"
verify_zip "$stage/package.zip"
mv "$stage/package.zip" "$ZIP"

SHA="$(shasum -a 256 "$ZIP" | cut -d' ' -f1)"
echo
echo "Built $ZIP"
echo "sha256 $SHA"
echo "To publish: attach the zip to GitHub release v$LOGIJUICE_VERSION, then set sha256 \"$SHA\" in Casks/logijuice.rb."
