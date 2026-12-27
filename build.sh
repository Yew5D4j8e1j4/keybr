#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SATI_DIR="${SATI_DIR:-$ROOT/../sati/src}"
SATI_MM_DIR="${SATI_MM_DIR:-$ROOT/../sati_multimedia/src}"
OUT="${OUT:-$ROOT/keybr}"

cmd="${1:-release}"

run_tests() {
    echo "=== Running keybr unit tests ==="
    local pkgs=(
        codec color history_format input_events io_google io_store
        keyboard language lesson math phonetic profile rand result
        settings textinput typing_test unicode
    )
    for p in "${pkgs[@]}"; do
        echo "  testing src/$p..."
        odin test "$ROOT/src/$p" -collection:keybr="$ROOT/src" -linker:lld
    done
    echo "=== All ${#pkgs[@]} packages passed ==="
}

build_bin() {
    local mode="$1"
    local flags=(-o:speed)
    if [[ "$mode" == "debug" ]]; then
        flags=(-debug)
    fi
    echo "=== Building keybr ($mode) -> $OUT ==="
    odin build "$ROOT/src/gui" \
        -collection:keybr="$ROOT/src" \
        -collection:sati="$SATI_DIR" \
        -collection:sati_mm="$SATI_MM_DIR" \
        -linker:lld \
        "${flags[@]}" \
        -out:"$OUT"
    ls -lh "$OUT"
}

case "$cmd" in
    release|build)
        build_bin release
        ;;
    debug)
        build_bin debug
        ;;
    test)
        run_tests
        ;;
    appimage)
        build_bin release
        exec bash "$ROOT/packaging/build-appimage.sh"
        ;;
    *)
        echo "Usage: $0 [release|debug|test|appimage]"
        exit 1
        ;;
esac
