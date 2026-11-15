#!/bin/bash
# Packages a built PinfocusDirect.app for direct download (#52): a DMG, notarized and stapled when notary
# credentials are given, and the Sparkle appcast carrying the DMG's EdDSA signature.
#
#   Tools/make_direct_release.sh path/to/Pinfocus.app output_dir [previous_appcast.xml]
#
# The app must already be signed the way it will ship (the Release workflow exports it with Developer ID;
# an ad-hoc build works for a local dry run). Writes `Pinfocus-<version>.dmg` and `appcast.xml` into
# output_dir; a previous appcast keeps its items, so the new one lists every version.
#
# Environment:
#   SIGNING_IDENTITY        signs the DMG, "Developer ID Application: …" when shipping; default "-" (ad-hoc,
#                           local dry runs: nothing is notarized and Gatekeeper is not consulted)
#   NOTARY_KEY_PATH, NOTARY_KEY_ID, NOTARY_ISSUER_ID
#                           App Store Connect API key for `notarytool`; with all three set the app and then the
#                           DMG are notarized and stapled, and Gatekeeper's verdict is checked
#   SPARKLE_PRIVATE_ED_KEY  the EdDSA private key (what `generate_keys -x` exports); unset → the key in the
#                           keychain, account "ed25519"
#   DOWNLOAD_URL_PREFIX     where the DMG will be served; default the GitHub release for tag v<version>
#   SPARKLE_BIN             directory holding `generate_appcast` and `sign_update`; default the copy SwiftPM
#                           fetched for PinfocusDirect (DerivedData/…/artifacts/sparkle/Sparkle/bin)
set -euo pipefail

app=${1:?usage: make_direct_release.sh Pinfocus.app output_dir [previous_appcast.xml]}
out=${2:?usage: make_direct_release.sh Pinfocus.app output_dir [previous_appcast.xml]}
previous_appcast=${3:-}
identity=${SIGNING_IDENTITY:--}
repo_url="https://github.com/khamkarsuraj/pinfocus"

plist="$app/Contents/Info.plist"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$plist")
build=$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$plist")
feed=$(/usr/libexec/PlistBuddy -c 'Print SUFeedURL' "$plist" 2>/dev/null || true)
[[ -n "$feed" ]] || { echo "$app has no SUFeedURL: not a direct-download build." >&2; exit 1; }
dmg_name="Pinfocus-$version.dmg"
url_prefix=${DOWNLOAD_URL_PREFIX:-$repo_url/releases/download/v$version/}

sparkle_bin=${SPARKLE_BIN:-$(find ~/Library/Developer/Xcode/DerivedData -maxdepth 6 -type d \
  -path '*/SourcePackages/artifacts/sparkle/Sparkle/bin' 2>/dev/null | head -1)}
[[ -x "$sparkle_bin/generate_appcast" ]] || { echo "generate_appcast not found; set SPARKLE_BIN." >&2; exit 1; }

notarize=false
if [[ -n "${NOTARY_KEY_PATH:-}" && -n "${NOTARY_KEY_ID:-}" && -n "${NOTARY_ISSUER_ID:-}" ]]; then
  notarize=true
elif [[ "$identity" != "-" ]]; then
  echo "Note: no notary credentials; the DMG will be signed but not notarized." >&2
fi

notarize_and_staple() {  # submission (zip or DMG), bundle to staple (the app inside the zip, or the DMG)
  xcrun notarytool submit "$1" --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID" --wait
  xcrun stapler staple "$2"
}

echo "Packaging Pinfocus $version ($build) from $app"
codesign --verify --deep --strict "$app"
if [[ "$identity" != "-" ]]; then
  codesign --display --verbose=2 "$app" 2>&1 | grep -q '^Authority=Developer ID Application' \
    || { echo "$app is not signed with Developer ID." >&2; exit 1; }
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$out"

if $notarize; then
  echo "Notarizing the app"
  ditto -c -k --keepParent "$app" "$work/app.zip"
  # The ticket is stapled to the app itself (stapler cannot staple a zip), so the copy in the DMG carries it.
  notarize_and_staple "$work/app.zip" "$app"
fi

echo "Building $dmg_name"
mkdir "$work/dmg"
ditto "$app" "$work/dmg/$(basename "$app")"
ln -s /Applications "$work/dmg/Applications"
hdiutil create -quiet -volname "Pinfocus $version" -srcfolder "$work/dmg" -fs HFS+ -format UDZO -ov "$out/$dmg_name"
if [[ "$identity" != "-" ]]; then
  codesign --sign "$identity" --timestamp "$out/$dmg_name"
fi
if $notarize; then
  echo "Notarizing the DMG"
  notarize_and_staple "$out/$dmg_name" "$out/$dmg_name"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$out/$dmg_name"
  spctl --assess --type execute --verbose=2 "$app"
fi

echo "Writing the appcast"
mkdir "$work/appcast"
cp "$out/$dmg_name" "$work/appcast/"
# generate_appcast continues whatever appcast already sits at its output path (the last three versions,
# its default), and only archives in the directory are signed or re-signed.
if [[ -n "$previous_appcast" ]]; then
  cp "$previous_appcast" "$out/appcast.xml"
else
  rm -f "$out/appcast.xml"
fi
key_args=()
if [[ -n "${SPARKLE_PRIVATE_ED_KEY:-}" ]]; then
  key_args=(--ed-key-file -)
fi
printf '%s' "${SPARKLE_PRIVATE_ED_KEY:-}" | "$sparkle_bin/generate_appcast" "${key_args[@]}" \
  --download-url-prefix "$url_prefix" \
  --link "https://khamkarsuraj.github.io/pinfocus/" \
  --full-release-notes-url "$repo_url/releases" \
  --maximum-deltas 0 \
  -o "$out/appcast.xml" \
  "$work/appcast"
# generate_appcast only warns when the app's SUPublicEDKey is not the private key's public half, and writes
# the item unsigned; Sparkle would then refuse the update.
signature=$(grep -o "<enclosure[^>]*${dmg_name}[^>]*>" "$out/appcast.xml" | grep -o 'sparkle:edSignature="[^"]*"' || true)
[[ -n "$signature" ]] || { echo "The appcast item for $dmg_name is unsigned: the private key does not match SUPublicEDKey." >&2; exit 1; }

cat <<SUMMARY

| Output | |
| --- | --- |
| DMG | $out/$dmg_name ($(du -h "$out/$dmg_name" | cut -f1 | tr -d ' ')), sha256 $(shasum -a 256 "$out/$dmg_name" | cut -d' ' -f1) |
| Download URL | $url_prefix$dmg_name |
| Appcast | $out/appcast.xml ($(grep -c '<item>' "$out/appcast.xml") items), feed $feed |
| Signed | $signature |
| Notarized | $notarize |
SUMMARY
