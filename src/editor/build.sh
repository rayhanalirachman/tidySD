#!/bin/sh
# Test the editor, build it for the browser and put it where the package serves it from.
# Needs `rustup target add wasm32-unknown-unknown` once.
set -e
cd "$(dirname "$0")"
cargo test --quiet --offline
RUSTFLAGS="--remap-path-prefix=$HOME=~" cargo build --release --offline --target wasm32-unknown-unknown
install -m 644 target/wasm32-unknown-unknown/release/tidysd_editor.wasm ../../inst/app/editor.wasm
