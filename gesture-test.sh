#!/bin/bash
set -eu
cd "$(dirname "$0")"
d="${1:-$PWD/build}/cache"
mkdir -p "$d"
d="$(cd "$d" && pwd)"
swiftc -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path "$d" -O Poses.swift Gesture.swift GestureTests/main.swift -o "$d/signcheck"
"$d/signcheck"
