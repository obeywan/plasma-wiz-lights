#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_DIR="$SCRIPT_DIR/package"
METADATA="$PKG_DIR/metadata.json"

if [[ ! -f "$METADATA" ]]; then
    echo "Error: metadata.json not found at $METADATA" >&2
    exit 1
fi

PLUGIN_ID="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["KPlugin"]["Id"])' "$METADATA")"
VERSION="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["KPlugin"]["Version"])' "$METADATA")"

cmd="${1:-install}"

require_cmd() {
    if ! command -v "$1" >/dev/null 2>&1; then
        echo "Error: required command '$1' not found." >&2
        [[ -n "${2:-}" ]] && echo "Hint: $2" >&2
        exit 1
    fi
}

case "$cmd" in
    install)
        require_cmd kpackagetool6 "Install KDE Frameworks 6 kpackage tools (e.g. 'kpackage' on Arch, 'kpackagetool6' on Debian/Ubuntu/Fedora)."
        if kpackagetool6 -t Plasma/Applet -s "$PLUGIN_ID" >/dev/null 2>&1; then
            echo "Upgrading $PLUGIN_ID ($VERSION)..."
            kpackagetool6 -t Plasma/Applet -u "$PKG_DIR"
        else
            echo "Installing $PLUGIN_ID ($VERSION)..."
            kpackagetool6 -t Plasma/Applet -i "$PKG_DIR"
        fi
        echo "Done! Add 'WiZ Lights' to your panel, system tray, or desktop (Enter Edit Mode → Add Widgets)."
        echo "If you upgraded a running widget, restart Plasma shell to reload QML changes:"
        echo "  systemctl --user restart plasma-plasmashell"
        ;;
    remove|uninstall)
        require_cmd kpackagetool6 "Install KDE Frameworks 6 kpackage tools."
        echo "Removing $PLUGIN_ID..."
        kpackagetool6 -t Plasma/Applet -r "$PLUGIN_ID"
        echo "Removed. Saved bulb/room/mode state remains in ~/.local/state/wiz-lights/."
        ;;
    pack)
        OUT="$SCRIPT_DIR/plasma-wiz-lights-v${VERSION}.plasmoid"
        rm -f "$OUT"
        if command -v zip >/dev/null 2>&1; then
            (cd "$PKG_DIR" && zip -r "$OUT" . -x '*/__pycache__/*' '*.pyc')
        else
            python3 - "$PKG_DIR" "$OUT" <<'PY'
import os, sys, zipfile
pkg_dir, out_path = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as zf:
    for root, dirs, files in os.walk(pkg_dir):
        dirs[:] = [d for d in dirs if d != "__pycache__"]
        for fname in sorted(files):
            if fname.endswith(".pyc"):
                continue
            full = os.path.join(root, fname)
            arc = os.path.relpath(full, pkg_dir)
            zf.write(full, arc)
PY
        fi
        echo "Created package: $OUT"
        ;;
    test)
        require_cmd plasmoidviewer "Install plasma-sdk (e.g. 'plasma-sdk' on Arch/Debian/Fedora)."
        exec plasmoidviewer -a "$PKG_DIR"
        ;;
    *)
        echo "Usage: $0 [install|remove|uninstall|pack|test]" >&2
        exit 1
        ;;
esac
