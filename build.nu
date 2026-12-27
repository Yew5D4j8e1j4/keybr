#!/usr/bin/env nu

# Build, test, and package keybr (Odin + Sati native desktop app).
# Usage:
#   ./build.nu            # build release binary
#   ./build.nu release    # build release binary
#   ./build.nu debug      # build debug binary
#   ./build.nu test       # run all 18 unit test suites
#   ./build.nu appimage   # build release binary + Keybr-x86_64.AppImage

const ROOT = (path self | path dirname)

def sati-dir [] {
    $env.SATI_DIR? | default ($ROOT | path join ".." "sati" "src" | path expand)
}

def sati-mm-dir [] {
    $env.SATI_MM_DIR? | default ($ROOT | path join ".." "sati_multimedia" "src" | path expand)
}

def out-bin [] {
    $env.OUT? | default ($ROOT | path join "keybr")
}

def build-bin [mode: string] {
    let out = (out-bin)
    let flags = if $mode == "debug" { ["-debug"] } else { ["-o:speed"] }
    print $"=== Building keybr \(($mode)\) -> ($out) ==="
    ^odin build ($ROOT | path join "src" "gui") ...[
        $"-collection:keybr=($ROOT | path join 'src')"
        $"-collection:sati=(sati-dir)"
        $"-collection:sati_mm=(sati-mm-dir)"
        "-linker:lld"
        ...$flags
        $"-out:($out)"
    ]
    ls $out
}

def run-tests [] {
    print "=== Running keybr unit tests ==="
    let pkgs = [
        codec color history_format input_events io_google io_store
        keyboard language lesson math phonetic profile rand result
        settings textinput typing_test unicode
    ]
    for p in $pkgs {
        print $"  testing src/($p)..."
        ^odin test ($ROOT | path join "src" $p) $"-collection:keybr=($ROOT | path join 'src')" "-linker:lld"
    }
    print $"=== All ($pkgs | length) packages passed ==="
}

def main [cmd: string = "release"] {
    match $cmd {
        "release" | "build" => {
            build-bin "release"
        }
        "debug" => {
            build-bin "debug"
        }
        "test" => {
            run-tests
        }
        "appimage" => {
            build-bin "release"
            ^bash ($ROOT | path join "packaging" "build-appimage.sh")
        }
        _ => {
            print "Usage: ./build.nu [release|debug|test|appimage]"
            exit 1
        }
    }
}
