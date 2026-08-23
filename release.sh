#!/bin/bash
# Package a universal Penguins.app into a zip you can send to someone.
#
# Without an Apple Developer ID this build is ad-hoc signed, so Gatekeeper will
# stop it on the recipient's Mac until they approve it once. The bundled
# "READ ME FIRST.txt" walks them through that.
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
STAGE="dist/Penguins-$VERSION"
ZIP="dist/Penguins-$VERSION.zip"

UNIVERSAL=1 ./build.sh

rm -rf "$STAGE" "$ZIP"
mkdir -p "$STAGE"
cp -R build/Penguins.app "$STAGE/"

cat > "$STAGE/READ ME FIRST.txt" <<'EOF'
Penguins
========

Leave your Mac alone for five minutes and penguins take over the screen.
Touch anything and they leave.

Works on macOS 10.15 Catalina or later, on both Intel and Apple Silicon.
You do NOT need Xcode or any developer tools -- this is a ready-built app.


INSTALLING
----------

1. Drag Penguins.app into your Applications folder.

2. Double-click it. macOS will refuse to open it and say something like
   "Apple could not verify Penguins is free of malware." This is expected --
   the app isn't signed with a paid Apple developer certificate. Click Done.

3. Open System Settings > Privacy & Security, scroll down to the Security
   section, and click "Open Anyway" next to the message about Penguins.
   Confirm with Touch ID or your password.

4. That's it. A small penguin icon appears in your menu bar. Everything is
   configured from there -- how long to wait, how many penguins, how big.

   Turn on "Launch at login" from that menu so it starts with your Mac.


IF THEY NEVER SHOW UP
---------------------

Your Mac's own screen saver or display sleep is probably starting first and
blanking over them. The penguin menu warns you when that's happening and
links to the right settings pane.


UNINSTALLING
------------

Quit from the menu bar icon, then drag Penguins.app to the Trash.


CHANGING THE SETTINGS
---------------------

Click the penguin in the menu bar. You can set how long to wait, how many
penguins (4 up to 200), and how big they are. It starts at 20 small ones.

On an older Intel Mac, keep the count modest -- a hundred penguins over a
full-screen overlay is more work for the graphics chip than it sounds.


The app asks for no permissions, collects nothing, and talks to no network.
EOF

ditto -c -k --keepParent "$STAGE" "$ZIP"

echo
echo "==> $ZIP  ($(du -h "$ZIP" | cut -f1))"
lipo -info "$STAGE/Penguins.app/Contents/MacOS/Penguins"
