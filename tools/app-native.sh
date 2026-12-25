#!/bin/bash
# Baut liblongcut.so für Handy und Emulator nach app/src/main/jniLibs (nicht in Git).
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=${ANDROID_HOME:-$HOME/Android/Sdk}
ndk=${ANDROID_NDK_HOME:-$(ls -d "$sdk"/ndk/* | sort -V | tail -1)}
out=${CARGO_TARGET_DIR:-$(cargo metadata --no-deps --format-version 1 | python3 -c "import json,sys;print(json.load(sys.stdin)[\"target_directory\"])")}
bin=$(echo "$ndk"/toolchains/llvm/prebuilt/*/bin)
for pair in aarch64:arm64-v8a x86_64:x86_64; do
  arch=${pair%%:*}; abi=${pair##*:}; target=$arch-linux-android
  rustup target add "$target" >/dev/null 2>&1
  linker=CARGO_TARGET_$(echo "$target" | tr a-z- A-Z_)_LINKER
  # 16-KB-Seiten sind ab Android 15 Pflicht auf manchen Geräten.
  env "$linker=$bin/${target}29-clang" RUSTFLAGS="-C link-arg=-Wl,-z,max-page-size=16384 --remap-path-prefix=$HOME=~" \
    nice cargo build --release -p longcut-jni --target "$target" --jobs "${JOBS:-8}"
  install -D "$out/$target/release/liblongcut.so" "app/src/main/jniLibs/$abi/liblongcut.so"
done
