#!/usr/bin/env python3
"""Drop candidates already reviewed. Usage: filter_reviewed.py reviewed.txt < in > out

reviewed.txt has one entry per line: `name` (any site) or `name host` (one site).
Lines starting with # are comments. Names compare case-insensitively.
"""
import json
import sys

reviewed = set()
for line in open(sys.argv[1]):
    line = line.split("#", 1)[0].strip()
    if line:
        parts = line.split()
        reviewed.add((parts[0].lower(), parts[1].lower() if len(parts) > 1 else "*"))

for line in sys.stdin:
    c = json.loads(line)
    name = c["name"].lower()
    if (name, "*") in reviewed or (name, c["host"] or "*") in reviewed:
        continue
    sys.stdout.write(line)
