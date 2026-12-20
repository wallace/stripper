#!/usr/bin/env bash
# Builds and runs the screenshot generator. Output: docs/screenshots/*.png (2880×1800).
set -euo pipefail
cd "$(dirname "$0")/../.."
out="$(mktemp -d)"
swiftc -swift-version 5 -O -o "$out/screenshots" \
  Sources/StripperCore/*.swift Sources/Stripper/WelcomeView.swift Tools/Screenshots/main.swift
"$out/screenshots" "$PWD"
