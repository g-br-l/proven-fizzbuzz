#!/usr/bin/env bash
# Checks the parts of the Rattle crate that AnTT can check without Rattle's compiler:
# specs/Lib.antt and the lemmas of proofs/Lib.antt.
#
# Rattle's compiler generates the module of the crate's types (the enum `Say`) and the
# prelude. Here a stand-in gives the same names from AnTT's own library, and only the
# import lines of the two files are swapped. Run ./verify.sh first, so that AnTT is built.
set -euo pipefail
cd "$(dirname "$0")"
root=$(cd .. && pwd)
vendor=$root/vendor
antt=$vendor/rattle/antt/target/release/antt
[ -x "$antt" ] || { echo "run ./verify.sh first"; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/src"
printf '{"name": "parts", "mounts": {"std": "%s/rattle/antt/lib", "native": "%s/rattle/antt/lib/native"}, "native-extensions": ["nat"]}\n' \
    "$vendor" "$vendor" > "$work/antt-project.json"

printf 'pub mod Types\npub mod Specs\npub mod Proofs\n' > "$work/src/Lib.antt"

# The stand-in for the enum that the compiler generates from `enum Say` in src/main.rt.
cat > "$work/src/Types.antt" <<'EOF'
from Prim.Native.Nat use ℕ
pub data Say : Type 0 where
  Fizz : Say
  Buzz : Say
  FizzBuzz : Say
  Number : ℕ → Say
EOF

# specs/Lib.antt, with its `from` lines swapped for the stand-ins.
{
    echo 'from Prim.Native.Nat use suc, zero, ℕ, ◌%◌, ◌<◌'
    echo 'from parts.Types use Buzz, Fizz, FizzBuzz, Number, Say'
    echo 'from native.Bool use eqb'
    echo 'from std.Bool use Bool, cond, ◌&&◌'
    echo 'from std.List use List, [], ◌++◌, ◌∷◌'
    echo 'from std.Path use ◌≡◌'
    grep -v '^from ' "$root/specs/Lib.antt"
} > "$work/src/Specs.antt"

# The lemmas of proofs/Lib.antt (everything between its imports and its rule set), plus a
# check by computation that the spec gives the right first 15 answers.
{
    echo 'from Prim.Native.Nat use suc, zero, ℕ, ◌%◌, ◌+◌, ◌-◌, ◌≤◌'
    echo 'from parts.Specs use answer, answers'
    echo 'from parts.Types use Buzz, Fizz, FizzBuzz, Number'
    echo 'from std.List use [], ◌++◌, ◌∷◌'
    echo 'from std.Logic use ◌≢◌'
    echo 'from std.Path use refl, ◌≡◌'
    sed -n '/^-- One more turn/,/^pub ruleset/p' "$root/proofs/Lib.antt" | grep -v '^pub ruleset'
    echo
    echo 'first_15 : answers 15 ≡ [ Number 1, Number 2, Fizz, Number 4, Buzz, Fizz, Number 7, Number 8, Fizz, Buzz, Number 11, Fizz, Number 13, Number 14, FizzBuzz ]'
    echo 'first_15 = refl'
} > "$work/src/Proofs.antt"

echo "\$ antt check --no-cache src    # specs/Lib.antt and the lemmas of proofs/Lib.antt"
(cd "$work" && ANTT_CACHE_DIR="$work/cache" "$antt" check --no-cache src)
