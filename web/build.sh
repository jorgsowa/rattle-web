#!/bin/bash
# Tests the stripped crates as 32-bit WebAssembly, and puts the finished page in web/build/site.
# TOOLCHAIN needs the target wasm32-unknown-unknown, and TEST_TOOLCHAIN, if it is another one, wasm32-wasip1.
set -euo pipefail
cd "$(dirname "$0")"

toolchain=${TOOLCHAIN:-stable}

# Names rustc too, since another one may come first in PATH.
cargo_of() {
    local rustc cargo
    rustc=$(rustup which --toolchain "$1" rustc)
    cargo=$(rustup which --toolchain "$1" cargo)
    shift
    RUSTC=$rustc "$cargo" "$@" --locked --target-dir build/target
}

python3 strip.py
CARGO_TARGET_WASM32_WASIP1_RUNNER="node --no-warnings $PWD/run-wasi.mjs" \
    cargo_of "${TEST_TOOLCHAIN:-$toolchain}" test --workspace --exclude rattle-web-demo --lib --target wasm32-wasip1
cargo_of "$toolchain" build --release --target wasm32-unknown-unknown

rm -rf build/site
mkdir build/site
cp page/* build/site/
cp build/target/wasm32-unknown-unknown/release/rattle_web_demo.wasm build/site/demo.wasm
node check.mjs
