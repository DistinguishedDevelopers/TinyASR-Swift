#!/bin/bash
# Builds Binaries/CTinyASR.xcframework (universal arm64 + x86_64 macOS static library + C header + module map)
# from https://github.com/dkaraush/tinyasr (GPL-3.0-or-later).
# Requires: rustup/cargo, Xcode command line tools. Usage: scripts/build-xcframework.sh [path-to-tinyasr-checkout]
set -euo pipefail
export PATH="$HOME/.cargo/bin:$PATH"
PKG="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${1:-$(mktemp -d)/tinyasr}"
[ -d "$SRC" ] || GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 https://github.com/dkaraush/tinyasr.git "$SRC"
cd "$SRC"

for target in aarch64-apple-darwin x86_64-apple-darwin; do
    rustup target add "$target"
    cargo build --release --features c-api --target "$target"
done

WORK="$(mktemp -d)"
mkdir -p "$WORK/include"
cp include/tinyasr.h "$WORK/include/"
cat > "$WORK/include/module.modulemap" <<'MAP'
module CTinyASR {
    header "tinyasr.h"
    export *
}
MAP
lipo -create \
    target/aarch64-apple-darwin/release/libtinyasr.a \
    target/x86_64-apple-darwin/release/libtinyasr.a \
    -output "$WORK/libtinyasr.a"

rm -rf "$PKG/Binaries/CTinyASR.xcframework"
mkdir -p "$PKG/Binaries"
xcodebuild -create-xcframework -library "$WORK/libtinyasr.a" -headers "$WORK/include" \
    -output "$PKG/Binaries/CTinyASR.xcframework"
echo "Built $PKG/Binaries/CTinyASR.xcframework"
