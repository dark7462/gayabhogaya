#!/bin/bash
set -eu
cd "$(dirname "$0")"
d="${1:-$PWD/build}/cache";mkdir -p "$d";d="$(cd "$d" && pwd)"
clang -O3 -ffast-math -fobjc-arc -mmacosx-version-min=14.0 -c Bridge.m -o "$d/streamtest.o"
swiftc -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path "$d" -import-objc-header Bridge.h -O Flight.swift Demo.swift Streaming.swift StreamTest/main.swift "$d/streamtest.o" -framework CoreMediaIO -o "$d/streamtest"
