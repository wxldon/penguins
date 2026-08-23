#!/bin/bash
# Build Penguins.app -- an idle-triggered XPenguins overlay for macOS.
# No Xcode project needed; just swiftc plus a hand-assembled .app bundle.
set -euo pipefail

cd "$(dirname "$0")"

APP="build/Penguins.app"
DEPLOY_TARGET="14.0"
SDK="$(xcrun --show-sdk-path)"

# Build a universal binary when possible so the same .app runs on Intel Macs too.
ARCHS=("arm64")
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
    ARCHS=("arm64" "x86_64")
fi

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj

for arch in "${ARCHS[@]}"; do
    echo "==> Compiling $arch"
    swiftc \
        -target "${arch}-apple-macos${DEPLOY_TARGET}" \
        -sdk "$SDK" \
        -framework AppKit \
        -framework QuartzCore \
        -framework ServiceManagement \
        -module-name Penguins \
        -O -whole-module-optimization \
        -o "build/obj/Penguins-${arch}" \
        Sources/*.swift
done

if [[ ${#ARCHS[@]} -gt 1 ]]; then
    lipo -create "${ARCHS[@]/#/build/obj/Penguins-}" -output "$APP/Contents/MacOS/Penguins"
else
    cp "build/obj/Penguins-${ARCHS[0]}" "$APP/Contents/MacOS/Penguins"
fi

cp Resources/Info.plist "$APP/Contents/Info.plist"
if [[ -f Resources/AppIcon.icns ]]; then
    cp Resources/AppIcon.icns "$APP/Contents/Resources/"
fi

# Ad-hoc signature: enough to run on this machine. Distributing to other people
# would need a Developer ID identity plus notarization instead.
codesign --force --sign - --timestamp=none "$APP"

echo "==> Built $APP"
