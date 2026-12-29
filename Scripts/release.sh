#!/bin/sh
# Builds dist/Glasdeck-<version>.zip with its checksum and the release notes from CHANGELOG.md.
#
# usage: Scripts/release.sh [tag]
#   With a tag, it has to match MARKETING_VERSION, and CHANGELOG.md needs an entry for the version.
#
# Without the following variables the app is signed ad hoc, and macOS blocks it on other Macs
# until the user allows it.
#   SIGN_IDENTITY, TEAM_ID                         Developer ID certificate in the keychain
#   NOTARY_KEY_FILE, NOTARY_KEY_ID, NOTARY_ISSUER  App Store Connect API key for the notarization
set -eu
cd "$(dirname "$0")/.."

log() { echo "==> $*"; }
fail() { echo "error: $*" >&2; exit 1; }

tag=${1:-}
version=$(sed -n 's/^MARKETING_VERSION = *//p' Config/Glasdeck.xcconfig)
[ -n "$version" ] || fail "MARKETING_VERSION is missing in Config/Glasdeck.xcconfig"
[ -z "$tag" ] || [ "$tag" = "v$version" ] || fail "tag $tag does not match MARKETING_VERSION $version"
if [ -n "${NOTARY_KEY_FILE:-}" ] && [ -z "${SIGN_IDENTITY:-}" ]; then fail "notarization needs SIGN_IDENTITY"; fi

section() { awk -v title="## [$1]" 'index($0, "## ") == 1 { on = index($0, title) == 1; next } on' CHANGELOG.md; }
mkdir -p dist
rm -f "dist/Glasdeck-$version.zip" "dist/Glasdeck-$version.zip.sha256" dist/notes.md
notes=$(section "$version")
if [ -z "$notes" ]; then
    [ -z "$tag" ] || fail "CHANGELOG.md has no entry for $version"
    notes=$(section Unreleased)
fi

log "building Glasdeck $version"
# Overrides Config/Local.xcconfig, whose certificate is only for this Mac.
set -- CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=${SIGN_IDENTITY:--}" "DEVELOPMENT_TEAM=${TEAM_ID:-}" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO
[ -z "${SIGN_IDENTITY:-}" ] || set -- "$@" OTHER_CODE_SIGN_FLAGS=--timestamp
xcodebuild -project Glasdeck.xcodeproj -scheme Glasdeck -configuration Release -destination 'generic/platform=macOS' \
    -derivedDataPath build/release -quiet "$@" clean build
app=build/release/Build/Products/Release/Glasdeck.app
codesign --verify --strict --deep "$app"

if [ -n "${NOTARY_KEY_FILE:-}" ]; then
    log "notarizing"
    ditto -c -k --keepParent "$app" build/release/notarize.zip
    xcrun notarytool submit build/release/notarize.zip --key "$NOTARY_KEY_FILE" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER" --wait
    # Fails if the notarization was refused.
    xcrun stapler staple "$app"
    spctl --assess --type execute --verbose "$app"
fi

log "packing"
ditto -c -k --keepParent "$app" "dist/Glasdeck-$version.zip"
(cd dist && shasum -a 256 "Glasdeck-$version.zip" > "Glasdeck-$version.zip.sha256")
{
    printf '%s\n' "$notes"
    [ -n "${NOTARY_KEY_FILE:-}" ] || printf '\n**This build is not notarized.** macOS blocks it at the first start. Allow it under System Settings › Privacy & Security › **Open Anyway**, or build Glasdeck yourself. macOS asks for the permissions again after every update.\n'
} > dist/notes.md
log "done: dist/Glasdeck-$version.zip"
