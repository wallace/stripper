#!/usr/bin/env bash
# Starts a release: sets the app version, bumps the build number, regenerates the
# Xcode project, and creates docs/releases/<version>.md for the release notes.
#
#   Tools/Release/bump-version.sh 1.2
#
# Then edit the notes, commit, merge to main, and push the tag v<version>; the
# Release workflow (.github/workflows/release.yml) does the rest.
set -euo pipefail
cd "$(dirname "$0")/../.."
version=${1:?usage: bump-version.sh <version, e.g. 1.2>}
[[ "$version" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || { echo "Version must look like 1.2 or 1.2.1"; exit 1; }

build=$(sed -n 's/^ *CURRENT_PROJECT_VERSION: "\([0-9]*\)"/\1/p' project.yml)
sed -i '' -E "s/^( *MARKETING_VERSION: )\"[^\"]*\"/\1\"$version\"/; s/^( *CURRENT_PROJECT_VERSION: )\"[0-9]*\"/\1\"$((build + 1))\"/" project.yml
xcodegen generate > /dev/null

notes="docs/releases/$version.md"
if [ ! -f "$notes" ]; then
  cat > "$notes" <<NOTES
## What's new

- 
NOTES
fi
echo "Version $version (build $((build + 1))). Write the release notes in $notes, then commit."
