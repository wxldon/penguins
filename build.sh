#!/bin/bash
# Build Penguins.app -- an idle-triggered XPenguins overlay for macOS.
# No Xcode project needed; just swiftc plus a hand-assembled .app bundle.
#
# Set UNIVERSAL=1 to build for Intel as well as Apple Silicon.
set -euo pipefail

cd "$(dirname "$0")"

APP="build/Penguins.app"
# 10.15 Catalina is the floor: below that there is no Swift 5 runtime in the OS.
DEPLOY_TARGET="${DEPLOY_TARGET:-10.15}"

# ---------------------------------------------------------------- toolchain

if ! command -v swiftc >/dev/null 2>&1; then
    cat >&2 <<'EOF'
error: swiftc not found.

Install the Xcode command line tools and try again:

    xcode-select --install
EOF
    exit 1
fi

# Collect every macOS SDK we can find. xcrun's default is often the Command Line
# Tools SDK even when xcode-select points at Xcode, and if that one is stale the
# standard library will not load -- so gather candidates and pick one that works.
SDK_CANDIDATES=()
add_sdk() { [[ -n "${1:-}" && -d "$1" ]] && SDK_CANDIDATES+=("$1"); }

add_sdk "$(xcrun --show-sdk-path 2>/dev/null || true)"
add_sdk "$(xcode-select -p 2>/dev/null)/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
add_sdk "/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
add_sdk "/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk"

if [[ ${#SDK_CANDIDATES[@]} -eq 0 ]]; then
    cat >&2 <<'EOF'
error: no macOS SDK found.

If you have Xcode installed, point the tools at it:

    sudo xcode-select -s /Applications/Xcode.app

Otherwise install the command line tools:

    xcode-select --install
EOF
    exit 1
fi

# xcrun --show-sdk-version breaks under exactly the mismatch described above,
# so read the version out of the SDK itself.
sdk_version_of() {
    /usr/libexec/PlistBuddy -c 'Print Version' "$1/SDKSettings.plist" 2>/dev/null \
        || echo unknown
}

SWIFT_VERSION="$(swiftc --version 2>/dev/null | head -1)"

toolchain_report() {
    echo "  swiftc:       $SWIFT_VERSION"
    echo "  developer:    $(xcode-select -p 2>/dev/null || echo unknown)"
    echo "  SDK:          ${SDK:-none}  (${SDK_VERSION:-unknown})"
    echo "  deployment:   macOS $DEPLOY_TARGET"
}

# ------------------------------------------------- SDK / target negotiation

# Older Swift drivers reject the "macos" triple form and want "macosx"; some
# reject an explicit deployment version entirely. Probe rather than assume,
# because guessing here is what broke on other people's machines.
PROBE_DIR="$(mktemp -d)"
trap 'rm -rf "$PROBE_DIR"' EXIT
echo 'public func _probe() {}' > "$PROBE_DIR/probe.swift"

probe() {  # probe <sdk> <triple-or-empty>
    local sdk="$1" triple="$2"
    local args=(-sdk "$sdk" -emit-object -o "$PROBE_DIR/probe.o" "$PROBE_DIR/probe.swift")
    [[ -n "$triple" ]] && args=(-target "$triple" "${args[@]}")
    swiftc "${args[@]}" >/dev/null 2>&1
}

HOST_ARCH="$(uname -m)"
ARCHS=("$HOST_ARCH")
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
    ARCHS=("arm64" "x86_64")
fi

# arm64 never existed before Big Sur, so that slice is floored at 11.0 regardless.
arch_target() {
    if [[ "$1" == "arm64" ]] && [[ "${DEPLOY_TARGET%%.*}" -lt 11 ]]; then
        echo "11.0"
    else
        echo "$DEPLOY_TARGET"
    fi
}

SDK=""
TRIPLE_FORM=""
USE_TARGET=1
for candidate in "${SDK_CANDIDATES[@]}"; do
    for form in macos macosx; do
        suffix="$form"
        ok=1
        for arch in "${ARCHS[@]}"; do
            probe "$candidate" "${arch}-apple-${form}$(arch_target "$arch")" || { ok=0; break; }
        done
        if [[ $ok -eq 1 ]]; then
            SDK="$candidate"; TRIPLE_FORM="$form"; break 2
        fi
    done
done

# Last resort for a host-only build: drop -target and let the deployment target
# come from the environment, which every toolchain honours.
if [[ -z "$SDK" && "${UNIVERSAL:-0}" != "1" ]]; then
    for candidate in "${SDK_CANDIDATES[@]}"; do
        if probe "$candidate" ""; then
            SDK="$candidate"; USE_TARGET=0; break
        fi
    done
fi

if [[ -z "$SDK" ]]; then
    SDK="${SDK_CANDIDATES[0]}"
    SDK_VERSION="$(sdk_version_of "$SDK")"
    echo "error: could not find a working SDK and target for macOS $DEPLOY_TARGET." >&2
    echo >&2
    toolchain_report >&2
    echo >&2
    echo "  SDKs tried:" >&2
    for c in "${SDK_CANDIDATES[@]}"; do
        echo "    $c  ($(sdk_version_of "$c"))" >&2
    done
    cat >&2 <<EOF

Penguins needs the macOS $DEPLOY_TARGET SDK or newer -- it uses CADisplayLink via
NSView.displayLink, which arrived in macOS 14.

Update Xcode from the App Store, or reinstall the command line tools:

    sudo rm -rf /Library/Developer/CommandLineTools
    xcode-select --install

If Xcode is installed but the tools point elsewhere:

    sudo xcode-select -s /Applications/Xcode.app
EOF
    exit 1
fi

SDK_VERSION="$(sdk_version_of "$SDK")"

echo "==> Toolchain"
toolchain_report

# ------------------------------------------------------------------- compile

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj

export MACOSX_DEPLOYMENT_TARGET="$DEPLOY_TARGET"

for arch in "${ARCHS[@]}"; do
    triple=""
    [[ $USE_TARGET -eq 1 ]] && triple="${arch}-apple-${TRIPLE_FORM}$(arch_target "$arch")"
    echo "==> Compiling $arch${triple:+ ($triple)}"

    args=(-sdk "$SDK"
          -framework AppKit -framework QuartzCore -framework ServiceManagement
          -module-name Penguins -O -whole-module-optimization
          -o "build/obj/Penguins-${arch}")
    [[ -n "$triple" ]] && args=(-target "$triple" "${args[@]}")

    swiftc "${args[@]}" Sources/*.swift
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
lipo -info "$APP/Contents/MacOS/Penguins" 2>/dev/null || true
