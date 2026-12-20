#!/usr/bin/env bash
# Lists tracking parameters from public lists that Link Stripper doesn't strip yet.
#
#   Tools/TrackerWatch/find-new-trackers.sh [out-dir]
#
# Writes <out-dir>/unhandled.jsonl (default build/tracker-watch): one candidate per
# line, minus names already reviewed in Tools/TrackerWatch/reviewed.txt. Each
# candidate is checked with the app's own TrackingRules.shouldStrip, so prefixes
# and per-site rules count.
set -euo pipefail
cd "$(dirname "$0")/../.."
out=${1:-build/tracker-watch}
mkdir -p "$out/src"

cp Tools/TrackerWatch/check.swift "$out/src/main.swift"
swiftc -O -o "$out/check" Sources/StripperCore/*.swift "$out/src/main.swift"

python3 Tools/TrackerWatch/collect.py > "$out/candidates.jsonl"
"$out/check" < "$out/candidates.jsonl" > "$out/not-stripped.jsonl"
python3 Tools/TrackerWatch/filter_reviewed.py Tools/TrackerWatch/reviewed.txt \
  < "$out/not-stripped.jsonl" > "$out/unhandled.jsonl"

echo "$(wc -l < "$out/candidates.jsonl" | tr -d ' ') candidates," \
     "$(wc -l < "$out/not-stripped.jsonl" | tr -d ' ') not stripped," \
     "$(wc -l < "$out/unhandled.jsonl" | tr -d ' ') not yet reviewed"
