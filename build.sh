#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${1:-$PWD/build}"
mkdir -p "$dest/cache"
dest="$(cd "$dest" && pwd)"
id="${BUNDLE_ID:-local.crowfall.studio.v21}"
ext="$id.Camera"
team="${TEAM_ID:-LOCALBUILD}"
identity="${SIGN_ID:--}"
if [[ "$identity" != "-" ]]; then
  : "${TEAM_ID:?Set TEAM_ID}" "${APP_PROFILE:?Set APP_PROFILE}" "${EXT_PROFILE:?Set EXT_PROFILE}" "${BUNDLE_ID:?Set BUNDLE_ID}"
fi
stage=$(mktemp -d "$dest/cache/package.XXXXXX")
app="$stage/Crowfall 2.1.app"
sys="$app/Contents/Library/SystemExtensions/$ext.systemextension"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$sys/Contents/MacOS"
cp Info.plist "$app/Contents/"
cp Crowfall.icns "$app/Contents/Resources/"
plutil -replace CFBundleIdentifier -string "$id" "$app/Contents/Info.plist"
info="$sys/Contents/Info.plist"
cp Extension/Info.plist "$info"
plutil -insert CFBundleIdentifier -string "$ext" "$info"
plutil -insert CFBundleExecutable -string "$ext" "$info"
plutil -insert HostIdentifier -string "$id" "$info"
plutil -replace CMIOExtension.CMIOExtensionMachServiceName -string "$team.$ext" "$info"
clang -O3 -fobjc-arc -mmacosx-version-min=14.0 Extension/main.m -framework Foundation -framework CoreMedia -framework CoreMediaIO -framework CoreVideo -o "$sys/Contents/MacOS/$ext"
clang -O3 -ffast-math -fobjc-arc -mmacosx-version-min=14.0 -c Bridge.m -o "$dest/cache/Bridge.o"
swiftc -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path "$dest/cache" -import-objc-header Bridge.h -O *.swift "$dest/cache/Bridge.o" -framework CoreMediaIO -framework SystemExtensions -framework ServiceManagement -o "$app/Contents/MacOS/Crowfall"
if [[ "$identity" = "-" ]];then
  codesign -fs - "$sys"
  codesign -fs - "$app"
else
  for target in extension host; do
    bundle="$sys"; ident="$ext"; profile="$EXT_PROFILE"
    if [[ $target = host ]]; then bundle="$app"; ident="$id"; profile="$APP_PROFILE"; fi
    security cms -D -i "$profile" > "$stage/$target.plist"
    actual=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' "$stage/$target.plist")
    [[ "$actual" == "$team.$ident" ]] || { echo "Provisioning profile mismatch for $ident"; exit 1; }
    cp "$profile" "$bundle/Contents/embedded.provisionprofile"
    ent="$stage/$target.entitlements"
    plutil -create xml1 "$ent"
    /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $team.$ident" -c "Add :com.apple.developer.team-identifier string $team" -c 'Add :com.apple.security.application-groups array' -c "Add :com.apple.security.application-groups:0 string $team.$ext" "$ent"
    if [[ $target = host ]]; then
       /usr/libexec/PlistBuddy -c "Add :com.apple.developer.system-extension.install bool true" -c "Add :com.apple.security.device.camera bool true" "$ent"
    else
       /usr/libexec/PlistBuddy -c "Add :com.apple.security.app-sandbox bool true" "$ent"
    fi
    codesign -fs "$identity" --options runtime --entitlements "$ent" "$bundle"
    # Do not keep decoded copies of provisioning profiles in the package.
    printf '' > "$stage/$target.plist"
  done
fi
codesign --verify --strict --deep "$app"
if [[ -e "$dest/Crowfall 2.1.app" ]];then mv "$dest/Crowfall 2.1.app" "$stage/previous.app";fi
mv "$app" "$dest/"
