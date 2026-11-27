#!/bin/zsh
set -eu
cd "${0:A:h}"
scratch="${TOKENLEDGER_BUILD_DIR:-$PWD/.build}"
destination="${1:-$PWD/build}"
# Sign in a clean temporary folder before copying the bundle into a synced Documents folder.
stage="$(mktemp -d "${TMPDIR:-/tmp}/tokenledger.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
app="$stage/TokenLedger.app"
swift build -c release --scratch-path "$scratch" --product TokenLedger
bin="$(swift build -c release --scratch-path "$scratch" --show-bin-path)"
mkdir -p "$app/Contents/MacOS"
install -m 755 "$bin/TokenLedger" "$app/Contents/MacOS/TokenLedger"
mkdir -p "$app/Contents/Resources"
cp -R Sources/TokenLedger/Resources/*.lproj "$app/Contents/Resources/"
install -m 644 Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
mkdir -p "$destination"
ditto --noextattr --norsrc "$app" "$destination/TokenLedger.app"
codesign --verify "$destination/TokenLedger.app"
print "Built $destination/TokenLedger.app"
