#!/bin/bash
set -eu
cd "$(dirname "$0")"
d="${1:-$PWD/build}/cache"
mkdir -p "$d"
d="$(cd "$d" && pwd)"
clang -O3 -ffast-math -fobjc-arc -mmacosx-version-min=14.0 -c Bridge.m -o "$d/integration.o"
swiftc -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path "$d" -import-objc-header Bridge.h -O Flight.swift Demo.swift Streaming.swift Studio.swift Camera.swift LemurLink.swift Room.swift Poses.swift Gesture.swift Native.swift IntegrationTest/main.swift "$d/integration.o" -framework CoreMediaIO -framework SystemExtensions -framework ServiceManagement -o "$d/integration"
