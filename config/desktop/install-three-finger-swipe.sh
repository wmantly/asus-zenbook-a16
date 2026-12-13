#!/bin/sh
# KWin script: 3-finger touchpad swipe up/down = Cycle Overview / Cycle Overview Opposite
# (what the built-in 4-finger swipe does), firing after ~1 cm instead of a full swipe.
# Tune `triggerAt` in contents/ui/main.qml (fraction of KWin's 200-unit swipe distance).
#   config/desktop/install-three-finger-swipe.sh            install/update and enable (as your user)
#   config/desktop/install-three-finger-swipe.sh --remove   disable and delete
# KWin caches a script's QML by path for the whole session: an update to an already loaded
# script only takes effect after logging out and back in.
set -e
here=$(cd "$(dirname "$0")" && pwd)
dst=$HOME/.local/share/kwin/scripts/three-finger-swipe
if [ "$1" = --remove ]; then
  kwriteconfig6 --file kwinrc --group Plugins --key three-finger-swipeEnabled false
  qdbus6 org.kde.KWin /KWin reconfigure
  rm -rf "$dst"; echo "removed"; exit 0
fi
mkdir -p "$dst"
cp -r "$here/three-finger-swipe/metadata.json" "$here/three-finger-swipe/contents" "$dst/"
kwriteconfig6 --file kwinrc --group Plugins --key three-finger-swipeEnabled true
qdbus6 org.kde.KWin /KWin reconfigure
echo "loaded: $(qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.isScriptLoaded three-finger-swipe)"
