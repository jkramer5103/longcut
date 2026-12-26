#!/usr/bin/env bash
# Everything Xcode needs, on a Mac: the Rust core as XCFramework, the test fixture,
# then the project. Needs rustup, Xcode and xcodegen.
set -euo pipefail
cd "$(dirname "$0")/.."
export IPHONEOS_DEPLOYMENT_TARGET=17.0
targets=(aarch64-apple-ios aarch64-apple-ios-sim)
rustup target add "${targets[@]}"
libs=()
for t in "${targets[@]}"; do
  cargo build --release --locked -p longcut-ffi --target "$t"
  libs+=(-library "${CARGO_TARGET_DIR:-target}/$t/release/liblongcut_ffi.a" -headers ffi/include)
done
mkdir -p ios/build
rm -rf ios/build/LongcutCore.xcframework
xcodebuild -create-xcframework "${libs[@]}" -output ios/build/LongcutCore.xcframework
env -u IPHONEOS_DEPLOYMENT_TARGET cargo run --release --locked -p longcut-wasm --bin fixture > ios/build/fixture.json
cd ios && xcodegen generate
