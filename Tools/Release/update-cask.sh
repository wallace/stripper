#!/usr/bin/env bash
# Sets the link-stripper cask in a checkout of silkyapps/homebrew-tap to a new
# version and checksum, and runs Homebrew's style check on it.
#
#   Tools/Release/update-cask.sh <tap-checkout-dir> <version> <sha256>
set -euo pipefail
tap=${1:?tap dir}; version=${2:?version}; sha=${3:?sha256}
cask="$tap/Casks/link-stripper.rb"
sed -i.bak -E "s/^(  version )\"[^\"]*\"/\1\"$version\"/; s/^(  sha256 )\"[^\"]*\"/\1\"$sha\"/" "$cask"
rm -f "$cask.bak"
grep -q "version \"$version\"" "$cask" && grep -q "sha256 \"$sha\"" "$cask" || { echo "Couldn't update $cask"; exit 1; }
brew style "$cask"
