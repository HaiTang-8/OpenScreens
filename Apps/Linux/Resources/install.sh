#!/bin/sh
# Puts OpenScreens in your own folders: the program in ~/.local/bin, and it
# in your applications with its icon. Nothing outside your home is changed.
#
#   ./install.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
data=${XDG_DATA_HOME:-$HOME/.local/share}
install -Dm755 "$here/openscreens" "$HOME/.local/bin/openscreens"
install -Dm644 "$here/com.burakgon.openscreens.desktop" "$data/applications/com.burakgon.openscreens.desktop"
install -Dm644 "$here/com.burakgon.openscreens.png" "$data/icons/hicolor/512x512/apps/com.burakgon.openscreens.png"
command -v update-desktop-database >/dev/null && update-desktop-database "$data/applications" 2>/dev/null || true
echo "OpenScreens is in your applications, and in ~/.local/bin as openscreens."
