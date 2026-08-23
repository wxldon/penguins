#!/bin/bash
# Build Penguins.app, install it to /Applications, and start it.
set -euo pipefail
cd "$(dirname "$0")"

./build.sh

DEST="/Applications/Penguins.app"

if pgrep -f "Penguins.app/Contents/MacOS/Penguins" >/dev/null; then
    echo "==> Stopping the running copy"
    pkill -f "Penguins.app/Contents/MacOS/Penguins" || true
    sleep 1
fi

echo "==> Installing to $DEST"
rm -rf "$DEST"
cp -R build/Penguins.app "$DEST"

echo "==> Launching"
open "$DEST"

cat <<'EOF'

Penguins is running. Look for the Tux icon in your menu bar.

  * They arrive after 5 minutes of no keyboard or trackpad activity.
  * Move the mouse or press a key and they leave immediately.
  * Turn on "Launch at login" from the menu to make it permanent.

One thing worth checking: if macOS's own screen saver or display sleep
kicks in sooner than the penguins do, it will blank right over them.
The menu warns you when that's the case.
EOF
