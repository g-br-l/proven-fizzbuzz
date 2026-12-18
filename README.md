# proven-fizzbuzz

> FizzBuzz has been tested on 1 to 100 more times than anyone can count.
> This one comes with a proof that it's right for every natural number there is.

No `%`. No `/`. No `*`. Just two counters rolling over, written in [Rattle](https://github.com/anthropics/rattle), Anthropic's verified programming language (**research preview**), with a contract that says it never lies:

```rattle
fn fizzbuzz_upto(limit: u64) -> Vec<Say>
    requires { specs.Fits limit }
    ensures { result ≡ specs.answers limit }
```

For **every** `limit`, not just the ones a test tries.

## Where this actually stands

The honest scoreboard, up front:

| | |
|---|---|
| **The Rattle program** ([`src/main.rt`](src/main.rt), [`specs/`](specs/), [`proofs/`](proofs/)) | ✍️ Written, **not compiled**. Rattle's compiler is a 4–6 hour build on a 32 GB x86-64 Linux machine, and nobody has run it on this yet. |
| **Its spec and its helper lemmas** | ✅ Checked by AnTT, the proof checker inside Rattle ([`check-rattle-parts.sh`](antt-proof/check-rattle-parts.sh)) |
| **The same algorithm, proven end to end** ([`antt-proof/`](antt-proof/)) | ✅ Checked by AnTT from scratch, rechecked by a second kernel, and 4 planted bugs refused |

So: the algorithm is machine-checked. The Rattle program is waiting for someone with a big machine and an afternoon. If you build it, open an issue with what the compiler said.

---

## Why bother?

Because "it passes the tests" and "it is correct" are different claims, and FizzBuzz is the smallest program where you can watch the gap.

[`antt-proof/bugs/`](antt-proof/bugs/) has a version that's wrong **only at n = 1001**:

```diff
 say n c3 c5 =
-    cond (eqb c3 0)
+    cond (eqb n 1001) fizz
+    (cond (eqb c3 0)
         (cond (eqb c5 0) fizzbuzz fizz)
-        (cond (eqb c5 0) buzz (number n))
+        (cond (eqb c5 0) buzz (number n)))
```

| | |
|---|---|
| Output for 1 to 100 | ✅ perfect |
| Unit test (first 15 values) | ✅ passes |
| The proof | ❌ **refused** |

A test suite checks the inputs you thought of. A proof checks the ones you didn't.

---

## The Rattle program

### The spec: the definition, written the obvious way

[`specs/Lib.antt`](specs/Lib.antt). This is the part you have to trust, so it's short enough to agree with in five seconds:

```antt
answer n =
    cond (divisible n 3 && divisible n 5) FizzBuzz
        (cond (divisible n 3) Fizz
            (cond (divisible n 5) Buzz
                (Number n)))

-- The answers for 1, 2, …, k, in order.
answers zero = []
answers (suc k) = answers k ++ [ answer (suc k) ]
```

`divisible n k` is `n % k == 0`. The `%` lives here, in the spec, and never in the code.

### The code: never divides

[`src/main.rt`](src/main.rt):

```rattle
#[total]
fn say(n: u64, three: u64, five: u64) -> Say
    requires { specs.InStep n three five }
    ensures { result ≡ specs.answer n }
{
    if three == 0 {
        if five == 0 { Say::FizzBuzz } else { Say::Fizz }
    } else {
        if five == 0 { Say::Buzz } else { Say::Number(n) }
    }
}

#[total]
fn fizzbuzz_upto(limit: u64) -> Vec<Say>
    requires { specs.Fits limit }
    ensures { result ≡ specs.answers limit }
{
    let mut said = Vec::new();
    let mut n: u64 = 1;
    let mut three: u64 = 1;
    let mut five: u64 = 1;
    while n <= limit {
        said.push(say(n, three, five));
        three = if three == 2 { 0 } else { three + 1 };
        five = if five == 4 { 0 } else { five + 1 };
        n += 1;
    }
    said
}
```

`#[total]` means Rattle has to prove it never panics and always terminates. `Fits` says `limit` is below `u64::MAX`, so `n += 1` can't overflow. `main` prints the first 100.

### The proof: a loop invariant

[`proofs/Invariants.antt`](proofs/Invariants.antt). The whole argument in one line: **the counters are always `n mod 3` and `n mod 5`, and `said` holds the answers so far.**

```antt
loop-n = λ now.
    (1 ≤ now.n) × (now.n ≤ now.limit + 1)
    × InStep now.n now.three now.five
    × (now.said ≡ answers (now.n - 1));
loop-n-measure = λ now. now.limit + 1 - now.n;
```

[`proofs/Lib.antt`](proofs/Lib.antt) adds the lemmas the default tactic needs: one more turn of the loop, and each counter wrapping in step with `n`.

---

## The checked proof: `antt-proof/`

Until the Rattle program meets its compiler, this is the part that has actually been verified. It's the same algorithm, written directly in AnTT:

```antt
fizzbuzz-correct : (limit : ℕ) → fizzbuzz_upto limit ≡ map fizzbuzz_spec (numbers 1 limit)
```

- **No escape hatches:** no axioms, no holes, no `sorry`. `antt report` lists `"assumed": []`.
- **From scratch:** `antt check --no-cache` re-checks everything, AnTT's standard library included.
- **Twice:** [`recheck-on-linux.sh`](antt-proof/recheck-on-linux.sh) rechecks the finished proof with AnTT's separate, slower "proved" kernel. Its authors proved the rules it applies are sound; that proof doesn't cover the code around the rules and isn't published. Both kernels: `passed`, `axioms: none` ([output](antt-proof/outputs/linux-proved-kernel-recheck.txt)).

### Try to break it

Four sabotaged copies of the implementation, with the spec and proof untouched. All four refused:

| Bug | What's wrong | First bad output | How it dies |
|---|---|---|---|
| [01-off-by-one-reset](antt-proof/bugs/01-off-by-one-reset/) | the 3-counter resets one tick late | n = 3 | `grind` hands back a **counterexample** |
| [02-fizz-before-fizzbuzz](antt-proof/bugs/02-fizz-before-fizzbuzz/) | says Fizz without asking about 5 | n = 15 | the per-number step no longer matches the spec |
| [03-loop-starts-at-zero](antt-proof/bugs/03-loop-starts-at-zero/) | the classic: starts at 0, not 1 | the very first one | the theorem no longer lines up |
| [04-wrong-only-at-1001](antt-proof/bugs/04-wrong-only-at-1001/) | lies at exactly one number | n = 1001 | refused, **while every test still passes** |

Bug 01 doesn't just fail. The checker points at the exact spot:

```text
src/Proof.antt:13:15: NoProofFound: in `next3-mod`: … `grind`: the goal does not follow.
  The hypotheses hold, and the goal fails, where it asks for `next3 (n % 3) ≡ suc n % 3`,
  at `next3 (n % 3)` = `3`, `suc n % 3` = `0`, `n` = `2`, …
```

At `n = 2` the counter goes to `3` when it should wrap to `0`.

---

## The fine print

Formal verification is only as honest as its caveats:

- **The Rattle program hasn't been compiled or verified.** Its syntax and contracts follow Rattle's own example programs, and its AnTT parts pass AnTT. But the compiler hasn't run, so treat `src/main.rt` as "should prove", not "proven". A first build will likely ask for a goal or two to be answered by hand.
- **Even once it builds,** a Rattle verdict rests on Rattle's [threat model](https://github.com/anthropics/rattle/blob/main/rattle/docs/THREAT_MODEL.md): a trusted frontend, and an x86/Linux model whose match with real hardware is tested, not proved.
- **AnTT's "accepted" rests on** ([its trusted base](https://github.com/anthropics/rattle/blob/main/antt/README.md#trusted-base)): its kernel; its elaborator, which turns the text into the statement the kernel checks; the Rust toolchain; and the `nat` native extension, which does natural-number arithmetic in Rust instead of in the kernel. That's why `antt report` marks the result `"clean": false`.
- **Research preview.** Neither Rattle nor AnTT is audited. AnTT's [soundness record](https://github.com/anthropics/rattle/blob/main/antt/docs/soundness-record.md) lists known ways to prove something false; its docs say they need made-up inputs, but they exist.
- **The spec is code too.** Whether `answer` *is* FizzBuzz is on you. That's why it's a handful of lines.
- **"Every natural number"** means 0, 1, 2, …. FizzBuzz has no negative inputs.

---

## Run it yourself

**The checked proof** needs git, [rustup](https://rustup.rs) and a C compiler. Tested on macOS (Apple Silicon).

```sh
cd antt-proof
./verify.sh                # build AnTT, check the proof, print the theorem, run FizzBuzz to 100
./verify.sh bugs           # watch all four bugs get refused
./check-rattle-parts.sh    # check the Rattle crate's spec and lemmas
./recheck-on-linux.sh      # optional, needs Docker: the second kernel
```

The first run clones Rattle at a pinned commit into `vendor/` (about 1 GB) and builds AnTT (8–15 minutes). After that, a check takes under a second.

**The Rattle program** needs x86-64 Linux with AVX2, 32 GiB of RAM and [Rattle's compiler, built from source](https://github.com/anthropics/rattle/blob/main/rattle/README.md#building-from-source) (4–6 hours). With Rattle's repository at `vendor/rattle`:

```sh
bazel run //:fizzbuzz      # prove it, then print FizzBuzz from 1 to 100
```

## What's in here

| Path | |
|---|---|
| [`src/main.rt`](src/main.rt) | the Rattle program: counters only, with contracts |
| [`specs/Lib.antt`](specs/Lib.antt) | the definition of FizzBuzz, which the contracts use |
| [`proofs/`](proofs/) | the loop invariant and the lemmas for Rattle's prover |
| `BUILD.bazel`, `MODULE.bazel` | the Bazel build for the Rattle crate |
| [`antt-proof/`](antt-proof/) | the same algorithm, fully checked in AnTT, with the bugs, scripts and saved outputs |
