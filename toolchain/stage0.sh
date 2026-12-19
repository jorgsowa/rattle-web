#!/bin/bash
# Runs only stage 0 of Rattle's bootstrap.sh: builds AnTT and generates the sources that it computes.
set -euo pipefail
cd /work/rattle/rattle
source bootstrap/steps.sh
mkdir -p build/stage1
export ANTT_CACHE_DIR=$PWD/build/stage1/antt-cache
build_antt
generate_sources
bootstrap/mounts/generate.sh
antt --version || true
sha256sum build/cargo/release/antt
