#!/usr/bin/env bash
# A second check with AnTT's proved kernel, which runs on Linux alone.
# It rechecks the finished proof terms with no elaborator and prints what the theorem rests on.
#
#   ./recheck-on-linux.sh    needs Docker; run ./verify.sh first so that vendor/ exists
#
# Builds AnTT inside a Linux container for this machine's own architecture (no emulation).
# Whole-program optimization is turned off so that the build fits in about 8 GB of memory.
set -euo pipefail
cd "$(dirname "$0")"
[ -d ../vendor/rattle/antt ] || { echo "run ./verify.sh first"; exit 1; }

docker run --rm \
    -v "$(cd ../vendor/rattle && pwd -P)":/rattle:ro \
    -v "$PWD/src":/fb/proof/src:ro -v "$PWD/antt-project.json":/fb/proof/antt-project.json:ro \
    -v fizzbuzz-antt-target:/target -v fizzbuzz-antt-rustup:/usr/local/rustup \
    -e CARGO_TARGET_DIR=/target -e CARGO_PROFILE_RELEASE_LTO=off -e CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16 \
    rust:1-bookworm bash -c '
set -eo pipefail
mkdir /antt && cd /rattle/antt && tar --exclude=./target -cf - . | tar -xf - -C /antt
cd /antt && cargo build --release -p antt -p antt-core 2>&1 | tail -1
mkdir -p /fb/vendor/rattle && ln -s /antt /fb/vendor/rattle/antt
cd /fb/proof && export ANTT_CACHE_DIR=$(mktemp -d)
echo "\$ antt check src   (Linux, empty cache directory)"
/target/release/antt check src
echo
echo "\$ antt-core --kernel both --allow-native-ext nat --show proven.Proof.fizzbuzz-correct \$ANTT_CACHE_DIR"
/target/release/antt-core --kernel both --allow-native-ext nat --show proven.Proof.fizzbuzz-correct "$ANTT_CACHE_DIR" | tail -3
'
