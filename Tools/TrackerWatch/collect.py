#!/usr/bin/env python3
"""Collect tracking-parameter names from public lists.

Writes JSON lines to stdout: {"name", "host", "source"}. host is "" for rules that
apply on every site. Only plain parameter names are kept; regex rules are skipped
because Link Stripper matches names and prefixes, not patterns.

Sources:
  ClearURLs rules       https://rules2.clearurls.xyz/data.minify.json
  AdGuard URL Tracking  https://filters.adtidy.org/extension/ublock/filters/17.txt
"""
import json
import re
import sys
import urllib.request

CLEARURLS = "https://rules2.clearurls.xyz/data.minify.json"
ADGUARD = "https://filters.adtidy.org/extension/ublock/filters/17.txt"
PLAIN = re.compile(r"^[A-Za-z0-9_.\-]+$")


def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent": "link-stripper-tracker-watch"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read().decode("utf-8")


def clearurls_host(provider, pattern):
    """Best guess at one host a ClearURLs provider applies to, from its URL regex."""
    if pattern in (".*", "^.*$"):
        return ""
    unescaped = pattern.replace("\\.", ".").replace("\\/", "/")
    m = re.search(r"([a-z0-9-]+\.(?:[a-z]{2,}\.)?[a-z]{2,})(?=[/\\)$?:]|$)", unescaped)
    if m and "(" not in m.group(1):
        return m.group(1)
    m = re.search(r"([a-z0-9-]{3,})\(\?:\\?\.", pattern) or re.search(r"([a-z0-9-]{3,})\(\?:\.", unescaped)
    return (m.group(1) if m else provider) + ".com"


def from_clearurls():
    data = json.loads(fetch(CLEARURLS))
    for provider, p in data["providers"].items():
        host = clearurls_host(provider, p.get("urlPattern", ""))
        for rule in p.get("rules", []) + p.get("referralMarketing", []):
            if PLAIN.match(rule):
                yield {"name": rule, "host": host, "source": f"ClearURLs ({provider})"}


def from_adguard():
    for line in fetch(ADGUARD).splitlines():
        line = line.strip()
        if not line or line.startswith(("!", "@@", "#")) or "$removeparam=" not in line:
            continue
        target, _, options = line.partition("$")
        hosts = []
        if target.startswith("||"):
            hosts = [target[2:].split("^")[0].split("/")[0]]
        name = None
        for opt in re.split(r",(?=[a-z\-]+[=,]|[a-z\-]+$)", options):
            if opt.startswith("removeparam="):
                name = opt[len("removeparam="):]
            elif opt.startswith("domain="):
                hosts += [d for d in opt[len("domain="):].split("|") if not d.startswith("~")]
        if not name or name.startswith(("/", "~")) or not PLAIN.match(name):
            continue
        for host in hosts or [""]:
            if "*" in host:
                continue
            yield {"name": name, "host": host.lower(), "source": "AdGuard URL Tracking"}


def main():
    seen = set()
    for gen in (from_clearurls, from_adguard):
        try:
            for c in gen():
                key = (c["name"].lower(), c["host"])
                if key not in seen:
                    seen.add(key)
                    print(json.dumps(c))
        except Exception as e:  # one list being down shouldn't hide the other
            print(f"warning: {gen.__name__} failed: {e}", file=sys.stderr)


if __name__ == "__main__":
    main()
