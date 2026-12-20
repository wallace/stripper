#!/usr/bin/env bash
# Prints the GitHub Release notes for a version: docs/releases/<version>.md, then
# the standard install section with the zip's SHA-256.
#
#   Tools/Release/release-notes.sh 1.2 <sha256>
set -euo pipefail
cd "$(dirname "$0")/../.."
version=${1:?version}; sha=${2:?sha256}
notes="docs/releases/$version.md"
[ -f "$notes" ] || { echo "Missing $notes (create it with bump-version.sh)" >&2; exit 1; }
cat "$notes"
cat <<NOTES

## Install

\`\`\`
brew install --cask silkyapps/tap/link-stripper
\`\`\`

Already installed with Homebrew? Run \`brew upgrade --cask link-stripper\`.

Or download **LinkStripper-$version.zip** below, unzip it, and move **Link Stripper** to Applications.

Requires macOS 14 Sonoma or later; runs natively on Apple-chip and Intel Macs. Signed with Developer ID and notarized by Apple.

SHA-256: \`$sha\`

More: https://silkyapps.com/link-stripper/ · Privacy: https://silkyapps.com/link-stripper/privacy/ · Tip jar: https://ko-fi.com/silkyapps
NOTES
