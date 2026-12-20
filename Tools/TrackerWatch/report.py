#!/usr/bin/env python3
"""Build the "Tracker watch" issue body and, if anything is new, a comment.

Usage: report.py unhandled.jsonl previous-body.md new-body.md new-comment.md

The issue body carries the previous run's candidate keys in a hidden, compressed
marker, so each run can tell what's new without storing state anywhere else.
new-comment.md is left empty when nothing is new (or on the first run).
"""
import base64
import collections
import json
import re
import sys
import zlib

MARK = re.compile(r"<!-- tracker-watch-state:([A-Za-z0-9+/=]+) -->")
MAX_BODY = 60000


def key(c):
    return f'{c["name"].lower()} {c["host"] or "*"}'


def encode(keys):
    return base64.b64encode(zlib.compress("\n".join(sorted(keys)).encode(), 9)).decode()


def decode(body):
    m = MARK.search(body or "")
    if not m:
        return None
    return set(zlib.decompress(base64.b64decode(m.group(1))).decode().splitlines())


def line(c):
    where = f'`{c["host"]}`' if c["host"] else "every site"
    note = f' **needs review:** {c["review"]}' if c.get("review") else ""
    return f'- [ ] `{c["name"]}` on {where} ({c["source"]}){note}'


def main():
    src, prev_path, body_path, comment_path = sys.argv[1:5]
    cands = [json.loads(l) for l in open(src) if l.strip()]
    keys = {key(c) for c in cands}
    previous = decode(open(prev_path).read()) if prev_path != "-" else None

    glob = sorted((c for c in cands if not c["host"]), key=lambda c: c["name"].lower())
    known = sorted((c for c in cands if c["host"] and c.get("knownSite")), key=lambda c: (c["host"], c["name"].lower()))
    by_host = collections.Counter(c["host"] for c in cands if c["host"] and not c.get("knownSite"))

    parts = [
        "Tracking parameters listed by [ClearURLs](https://github.com/ClearURLs/Rules) and "
        "[AdGuard's URL Tracking filter](https://github.com/AdguardTeam/AdguardFilters) that "
        "Link Stripper doesn't remove yet. Updated weekly by the *Tracker watch* workflow; "
        "new entries are also posted as a comment.",
        "",
        "To handle one, add it to `Sources/StripperCore/TrackingRules.swift`. To stop it being "
        "listed, add it to `Tools/TrackerWatch/reviewed.txt`.",
        "",
        f"**{len(cands)} not handled:** {len(glob)} on every site, {len(known)} on sites "
        f"Link Stripper already has rules for, {sum(by_host.values())} on {len(by_host)} other sites.",
        "",
        f"## On every site ({len(glob)})",
        *[line(c) for c in glob],
        "",
        f"## On sites with rules already ({len(known)})",
        *[line(c) for c in known],
        "",
        f"## Other sites ({len(by_host)}), by number of parameters",
        *[f"- `{h}`: {n}" for h, n in by_host.most_common(100)],
        *([f"- …and {len(by_host) - 100} more sites (see the workflow run's artifact)"] if len(by_host) > 100 else []),
    ]
    state = f"\n<!-- tracker-watch-state:{encode(keys)} -->\n"
    body = "\n".join(parts)
    if len(body) + len(state) > MAX_BODY:
        cut = body[: MAX_BODY - len(state) - 200].rsplit("\n", 1)[0]
        body = cut + "\n\n*List truncated; the workflow run's artifact has all of it.*"
    open(body_path, "w").write(body + state)

    comment = ""
    if previous is not None:
        new = sorted((c for c in cands if key(c) not in previous),
                     key=lambda c: (bool(c["host"]), not c.get("knownSite"), c["host"], c["name"].lower()))
        if new:
            comment = "\n".join([f"**{len(new)} new since the last run:**", "", *[line(c) for c in new[:300]]])
            if len(new) > 300:
                comment += f"\n\n…and {len(new) - 300} more (see the workflow run's artifact)."
    open(comment_path, "w").write(comment)
    print(f"{len(cands)} candidates; {'first run' if previous is None else str(len(keys - previous)) + ' new'}")


if __name__ == "__main__":
    main()
