#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root="$PWD"
./stream-test.sh "$root/build"
dir=$(mktemp -d "$root/build/decoder.XXXXXX")
cd "$dir"
git clone --quiet --depth 1 --branch 0.5.0 https://github.com/steelbrain/IPCamKit.git IPCamKit
[[ "$(git -C IPCamKit rev-parse HEAD)" = b9440338471a757728ce63f0585c807ca71ea8c8 ]]
for name in VideoDecoder NALProcessor; do
    curl -fsSL "https://raw.githubusercontent.com/steelbrain/LemurCam/v1.7/App/RTSP/$name.swift" -o "$name.swift"
done
shasum -a 256 -c - <<'HASHES'
a953182a089ba504cc26c3cec5e9b0e9ee6efbe1e40794deefa33d797834738c  VideoDecoder.swift
d063c24bc4526012dd6485213fcb39bcbf065ce86507005e79dcb98224b6041a  NALProcessor.swift
HASHES
sources=()
while IFS= read -r -d '' file; do sources+=("$file"); done < <(find IPCamKit/Sources/IPCamKit -name '*.swift' -print0)
swiftc -swift-version 6 -module-cache-path "$root/build/cache" -parse-as-library -emit-module -emit-library -module-name IPCamKit "${sources[@]}" -o "$dir/libIPCamKit.dylib"
swiftc -swift-version 5 -I "$dir" -L "$dir" -lIPCamKit -module-cache-path "$root/build/cache" -parse-as-library VideoDecoder.swift NALProcessor.swift "$root/LemurTest/Probe.swift" -o verify
python3 "$root/LemurTest/run.py" "$root/build/cache/streamtest" "$dir/verify" "${1:-11}"
