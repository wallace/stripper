#!/usr/bin/env bash
# Builds the direct-download (Homebrew) release of Link Stripper:
# a universal, Developer ID–signed, notarized and stapled app, zipped.
#
#   Tools/Release/release-direct.sh                 # build, sign, notarize, staple, zip
#   Tools/Release/release-direct.sh --no-notarize   # stop after signing (for testing)
#
# Output: build/direct/LinkStripper-<version>.zip and its SHA-256, which the
# Homebrew cask needs.
#
# Needs, once:
#   • a Developer ID Application certificate for team 9UYBB522EV in your keychain
#     (Xcode › Settings › Accounts › Manage Certificates › + › Developer ID Application;
#     only the team's Account Holder can create it)
#   • notary credentials in the keychain under the profile name below:
#     xcrun notarytool store-credentials silkyapps-notary \
#       --apple-id <your Apple ID> --team-id 9UYBB522EV --password <app-specific password>
set -euo pipefail
cd "$(dirname "$0")/../.."

notarize=1
[ "${1:-}" = "--no-notarize" ] && notarize=0
profile=${NOTARY_PROFILE:-silkyapps-notary}

# In CI there's no keychain or Xcode account: an App Store Connect API key (Admin
# role, for cloud-managed Developer ID signing) does both jobs instead. Set
# ASC_KEY_PATH (the .p8 file), ASC_KEY_ID and ASC_ISSUER_ID to use it.
xcode_auth=() notary_auth=(--keychain-profile "$profile")
if [ -n "${ASC_KEY_PATH:-}" ]; then
  xcode_auth=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID"
              -authenticationKeyIssuerID "$ASC_ISSUER_ID")
  notary_auth=(--key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
fi
out=build/direct
archive=$out/LinkStripper.xcarchive
export_dir=$out/export
app="$export_dir/Link Stripper.app"

step() { printf '\n▸ %s\n' "$*"; }
fail() { printf '✘ %s\n' "$*" >&2; exit 1; }

rm -rf "$out"; mkdir -p "$out"

step "Archiving (Release, universal, DIRECT_DISTRIBUTION)"
xcodebuild archive -scheme LinkStripper -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$archive" \
  SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) DIRECT_DISTRIBUTION' \
  -allowProvisioningUpdates ${xcode_auth[@]+"${xcode_auth[@]}"} > "$out/archive.log" 2>&1 \
  || fail "Archive failed; see $out/archive.log"

step "Exporting with Developer ID"
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$export_dir" \
  -exportOptionsPlist Tools/Release/ExportOptions-direct.plist \
  -allowProvisioningUpdates ${xcode_auth[@]+"${xcode_auth[@]}"} > "$out/export.log" 2>&1 \
  || fail "Export failed; see $out/export.log (no Developer ID Application certificate?)"

version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
build=$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$app/Contents/Info.plist")
zip="$out/LinkStripper-$version.zip"

step "Checking the signed app ($version, build $build)"
archs=$(lipo -archs "$app/Contents/MacOS/Link Stripper")
[[ "$archs" == *arm64* && "$archs" == *x86_64* ]] || fail "Not universal: $archs"
echo "  architectures: $archs"
authority=$(codesign -dvv "$app" 2>&1 | grep -m1 '^Authority=' || true)
[[ "$authority" == *"Developer ID Application"* ]] || fail "Not signed with Developer ID: $authority"
echo "  ${authority}"
codesign --verify --deep --strict "$app" || fail "Signature doesn't verify"
flags=$(codesign -dv "$app" 2>&1 | grep -o 'flags=[^ ]*' || true)
[[ "$flags" == *runtime* ]] || fail "Hardened runtime is off ($flags)"
entitlements=$(codesign -d --entitlements - --xml "$app" 2>/dev/null)
[[ "$entitlements" == *app-sandbox* ]] || fail "App Sandbox entitlement missing"
[[ "$entitlements" != *get-task-allow* ]] || fail "Debug entitlement get-task-allow present"
echo "  hardened runtime, sandboxed, no debug entitlement"

if [ $notarize = 0 ]; then
  ditto -c -k --keepParent "$app" "$zip"
  step "Signed but NOT notarized (--no-notarize): $zip"
  exit 0
fi

xcrun notarytool history "${notary_auth[@]}" > /dev/null 2>&1 \
  || fail "No working notary credentials (keychain profile '$profile' or ASC_KEY_*). See the top of this script."

step "Notarizing (usually a few minutes)"
ditto -c -k --keepParent "$app" "$out/notarize.zip"
xcrun notarytool submit "$out/notarize.zip" "${notary_auth[@]}" --wait \
  --output-format json > "$out/notary.json" || true
status=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("status",""))' "$out/notary.json")
id=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("id",""))' "$out/notary.json")
if [ "$status" != "Accepted" ]; then
  [ -n "$id" ] && xcrun notarytool log "$id" "${notary_auth[@]}" "$out/notary-log.json" || true
  fail "Notarization $status; see $out/notary-log.json"
fi
echo "  accepted ($id)"

step "Stapling and running Homebrew's Gatekeeper checks"
xcrun stapler staple "$app" > /dev/null
xcrun stapler validate "$app" > /dev/null
codesign --verify -R=notarized --check-notarization "$app" || fail "codesign: not notarized"
spctl --assess --type execute -vv "$app" 2>&1 | sed 's/^/  /'
if command -v gktool > /dev/null; then gktool scan "$app" 2>&1 | sed 's/^/  /'; fi

ditto -c -k --keepParent "$app" "$zip"
sha=$(shasum -a 256 "$zip" | cut -d' ' -f1)
step "Done"
echo "  $zip"
echo "  version \"$version\""
echo "  sha256 \"$sha\""
# For CI: machine-readable results.
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  { echo "version=$version"; echo "zip=$zip"; echo "sha256=$sha"; } >> "$GITHUB_OUTPUT"
fi
