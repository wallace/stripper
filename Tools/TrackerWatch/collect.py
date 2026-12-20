#!/usr/bin/env python3
"""Collect tracking-parameter names from public lists.

Writes JSON lines to stdout: {"name", "host", "source", "review"?}. host is "" for
rules that apply on every site. Only plain parameter names are kept; regex rules are
skipped because Link Stripper matches names and prefixes, not patterns.

"review" is set, with a reason, when a rule can't be applied as safely as the list
applies it, for example because the list skips some pages that Link Stripper can't
tell apart. import-rules.py never imports those; they need a person to decide.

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
        pattern = p.get("urlPattern", "")
        host = clearurls_host(provider, pattern)
        if provider.lower().startswith("clearurlstest"):
            continue
        if host and p.get("exceptions"):
            review = "ClearURLs skips some pages on this site"
        elif host and host not in pattern.replace("\\.", ".").replace("\\/", "/"):
            review = "site guessed from a pattern"
        elif host:
            review = "ClearURLs site rule; check it doesn't change what the page shows"
        else:
            review = None
        for rule in p.get("rules", []) + p.get("referralMarketing", []):
            if PLAIN.match(rule):
                c = {"name": rule, "host": host, "source": f"ClearURLs ({provider})"}
                if review:
                    c["review"] = review
                yield c


def adguard_exceptions(lines):
    """(name, host) pairs AdGuard deliberately exempts; name "*" means every name."""
    out = set()
    for line in lines:
        if not line.startswith("@@") or "removeparam" not in line:
            continue
        target, _, options = line[2:].partition("$")
        host = target[2:].split("^")[0].split("/")[0].lower() if target.startswith("||") else ""
        m = re.search(r"removeparam=([^,]+)", options)
        out.add(((m.group(1).lower() if m else "*"), host))
    return out


def from_adguard():
    lines = fetch(ADGUARD).splitlines()
    exempt = adguard_exceptions(lines)
    exempt_names = {n for n, _ in exempt}
    for line in lines:
        line = line.strip()
        if not line or line.startswith(("!", "@@", "#")) or "$removeparam=" not in line:
            continue
        target, _, options = line.partition("$")
        hosts = []
        if target.startswith("||"):
            rest = target[2:]
            host = re.split(r"[\^/]", rest, 1)[0]
            # Only plain domain rules: a path after the domain means the rule is
            # narrower than the whole site, which Link Stripper can't express.
            if rest != host and not rest.startswith(host + "^") or "/" in rest:
                continue
            hosts = [host]
        elif target:
            continue  # URL-pattern rules (paths, wildcards) aren't site-wide
        name = None
        for opt in re.split(r",(?=[a-z\-]+[=,]|[a-z\-]+$)", options):
            if opt.startswith("removeparam="):
                name = opt[len("removeparam="):]
            elif opt.startswith("domain="):
                hosts += [d for d in opt[len("domain="):].split("|") if not d.startswith("~")]
        if not name or name.startswith(("/", "~")) or not PLAIN.match(name):
            continue
        for host in hosts or [""]:
            # "*" and a trailing "." (AdGuard's "any top-level domain") can't be
            # matched by Link Stripper's domain rules.
            if host and ("*" in host or host.endswith(".") or "." not in host):
                continue
            c = {"name": name, "host": host.lower(), "source": "AdGuard URL Tracking"}
            if name.lower() in exempt_names or (host and ("*", host.lower()) in exempt):
                c["review"] = "AdGuard exempts it on some sites"
            yield c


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
