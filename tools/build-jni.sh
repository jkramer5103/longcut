#!/usr/bin/env bash
# Baut libumweg.so für arm64-v8a auf dem ARM-Server (native LLVM mit NDK-Sysroot).
set -e
cd "$(dirname "$0")/.."
export PATH=$HOME/.cargo/bin:$PATH CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-$HOME/build/umweg/target}
export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER=$HOME/opt/ndk-arm/bin/aarch64-linux-android21-clang
# 16-KB-Seiten sind ab Android 15 Pflicht.
export CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS="-C link-arg=-Wl,-z,max-page-size=16384 -C strip=symbols"
cargo build --release -p umweg-jni --target aarch64-linux-android
out=${1:-app/src/main/jniLibs/arm64-v8a}
mkdir -p "$out"
cp "$CARGO_TARGET_DIR/aarch64-linux-android/release/libumweg.so" "$out/"
