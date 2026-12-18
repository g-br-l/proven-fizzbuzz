#!/usr/bin/env bash
# Build AnTT (Rattle's proof checker) and check the FizzBuzz proof from scratch.
#
#   ./verify.sh          check the proof, print the theorem, run FizzBuzz to 100
#   ./verify.sh bugs     check each buggy copy in bugs/ and show that it is refused
#
# Needs: git, rustup (https://rustup.rs) and a C compiler. The first run clones the
# Rattle repository (about 1 GB) into ../vendor/ and builds AnTT (about 15 minutes).
set -uo pipefail
cd "$(dirname "$0")"

RATTLE_REPO=https://github.com/anthropics/rattle.git
RATTLE_COMMIT=3237c1496bb7566637d2bacf51c67d8c984d4e56   # the commit this was checked with
VENDOR=../vendor
ANTT_DIR=$VENDOR/rattle/antt
ANTT=${ANTT:-$ANTT_DIR/target/release/antt}

if [ -t 1 ]; then say() { printf '\n\033[1m== %s\033[0m\n' "$*"; }; else say() { printf '\n== %s\n' "$*"; }; fi

# ---- get AnTT
if [ ! -d "$ANTT_DIR" ]; then
    say "Cloning Rattle at $RATTLE_COMMIT"
    mkdir -p "$VENDOR"
    git clone --filter=blob:none --no-checkout "$RATTLE_REPO" "$VENDOR/rattle" || exit 1
    git -C "$VENDOR/rattle" checkout -q "$RATTLE_COMMIT" || exit 1
fi
if [ ! -x "$ANTT" ]; then
    say "Building AnTT (about 15 minutes)"
    (cd "$ANTT_DIR" && cargo build --release -p antt -p antt-core) || exit 1
fi
ANTT=$(cd "$(dirname "$ANTT")" && pwd)/$(basename "$ANTT")

# A check with an empty cache of its own, so that nothing from an earlier run is trusted.
fresh_check() {
    local cache; cache=$(mktemp -d)
    ANTT_CACHE_DIR="$cache" "$ANTT" check --no-cache "$1"
    local status=$?
    rm -rf "$cache"
    return $status
}

# Code with the comments (`-- …`) taken out.
code_of() { sed 's/--.*$//' "$1"; }

if [ "${1:-}" = bugs ]; then
    failures=0
    for bug in bugs/*/; do
        bug=${bug%/}
        say "$bug: $(grep -o 'BUG: .*' "$bug/FizzBuzz.antt")"
        work=$(mktemp -d)
        mkdir "$work/proof"
        cp -R antt-project.json src "$work/proof/"
        ln -s "$(cd "$VENDOR" && pwd)" "$work/vendor"
        cp "$bug/FizzBuzz.antt" "$work/proof/src/FizzBuzz.antt"
        echo "\$ antt check --no-cache src    # the proof and the theorem are unchanged; only FizzBuzz.antt is"
        (cd "$work/proof" && fresh_check src) 2>&1 | tee "$bug/verifier-output.txt"
        status=${PIPESTATUS[0]}
        rm -rf "$work"
        if [ "$status" -eq 0 ]; then
            echo "!! $bug was ACCEPTED, but it should have been refused"; failures=$((failures + 1))
        else
            echo "-> refused (exit $status), as it should be"
        fi
    done
    exit $failures
fi

say "The implementation has no %, / or *"
if code_of src/FizzBuzz.antt | grep -nE '[%/*]'; then
    echo "!! found one in src/FizzBuzz.antt"; exit 1
fi
echo "ok: src/FizzBuzz.antt"

say "No axioms, no holes, no extra trust"
if grep -n '"axioms"' antt-project.json || for f in src/*.antt; do code_of "$f"; done | grep -nwE 'axiom|postulate'; then
    echo "!! found an axiom"; exit 1
fi
echo "ok: the project file lists no axioms, and no source declares one"

say "Checking every file with an empty cache"
echo "\$ antt check --no-cache src"
fresh_check src || { echo "!! the check failed"; exit 1; }

say "The theorem, as the checker states it"
echo "\$ antt type src/Proof.antt proven.Proof.fizzbuzz-correct"
"$ANTT" type src/Proof.antt proven.Proof.fizzbuzz-correct || exit 1

say "Running it: FizzBuzz from 1 to 100"
echo "\$ antt nf src/Run.antt proven.Run.first_100"
"$ANTT" nf src/Run.antt proven.Run.first_100 || exit 1
