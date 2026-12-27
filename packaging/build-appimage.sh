#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="${BIN:-$ROOT/keybr}"
APPDIR="$ROOT/build/AppDir"
OUT_APPIMAGE="${OUT_APPIMAGE:-$ROOT/Keybr-x86_64.AppImage}"
TOOL_CACHE="${APPIMAGETOOL_CACHE:-$ROOT/../lib/appimagetool-x86_64.AppImage}"
RUNTIME_CACHE="${APPIMAGE_RUNTIME_CACHE:-$ROOT/../lib/runtime-x86_64}"

if [[ ! -x "$BIN" ]]; then
    echo "error: binary not found at $BIN — run ./build.sh release first"
    exit 1
fi

rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/bin" "$APPDIR/usr/share/icons/hicolor/256x256/apps" "$APPDIR/usr/share/icons/hicolor/96x96/apps"

cp "$BIN" "$APPDIR/usr/bin/keybr"
chmod +x "$APPDIR/usr/bin/keybr"
strip --strip-unneeded "$APPDIR/usr/bin/keybr" 2>/dev/null || true

cp "$ROOT/assets/icons/keybr-256.png" "$APPDIR/keybr.png"
cp "$ROOT/assets/icons/keybr-256.png" "$APPDIR/.DirIcon"
cp "$ROOT/assets/icons/keybr-256.png" "$APPDIR/usr/share/icons/hicolor/256x256/apps/keybr.png"
cp "$ROOT/assets/icons/keybr-96.png"  "$APPDIR/usr/share/icons/hicolor/96x96/apps/keybr.png"

cat > "$APPDIR/keybr.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Keybr
GenericName=Typing Tutor
Comment=Touch typing tutor
Exec=keybr
Icon=keybr
Terminal=false
Categories=Education;
StartupWMClass=keybr
EOF

cat > "$APPDIR/AppRun" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
HERE="$(dirname "$(readlink -f "${0}")")"
exec "$HERE/usr/bin/keybr" "$@"
EOF
chmod +x "$APPDIR/AppRun"

APPIMAGETOOL=""
if command -v appimagetool >/dev/null 2>&1; then
    APPIMAGETOOL="$(command -v appimagetool)"
else
    if [[ ! -x "$TOOL_CACHE" ]]; then
        echo "=== Downloading appimagetool-x86_64.AppImage -> $TOOL_CACHE ==="
        mkdir -p "$(dirname "$TOOL_CACHE")"
        curl -fL "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage" \
            -o "$TOOL_CACHE"
        chmod +x "$TOOL_CACHE"
    fi
    APPIMAGETOOL="$TOOL_CACHE"
fi

if [[ ! -f "$RUNTIME_CACHE" ]]; then
    echo "=== Downloading AppImage type2 runtime -> $RUNTIME_CACHE ==="
    mkdir -p "$(dirname "$RUNTIME_CACHE")"
    curl -4 -fL "https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64" \
        -o "$RUNTIME_CACHE"
fi

echo "=== Building $OUT_APPIMAGE ==="
rm -f "$OUT_APPIMAGE"
ARCH=x86_64 "$APPIMAGETOOL" --appimage-extract-and-run --no-appstream --runtime-file "$RUNTIME_CACHE" "$APPDIR" "$OUT_APPIMAGE"
chmod +x "$OUT_APPIMAGE"
ls -lh "$OUT_APPIMAGE"
