# proven-fizzbuzz

> FizzBuzz has been tested on 1 to 100 more times than anyone can count.
> This one is **proven** for every natural number there is.

No `%`. No `/`. No `*`. Just two counters rolling over, and a machine-checked theorem that they never lie.

```antt
fizzbuzz-correct : (limit : ℕ) → fizzbuzz_upto limit ≡ map fizzbuzz_spec (numbers 1 limit)
```

For **every** `limit`, the counter version prints exactly what the textbook definition says. Not "for the inputs we tried". For all of them, including the ones nobody will ever run.

Checked by [AnTT](https://github.com/anthropics/rattle/tree/main/antt), the proof assistant inside Anthropic's [Rattle](https://github.com/anthropics/rattle) verified language. ⚠️ **Research preview.** Read [the fine print](#the-fine-print) before you dunk on this, or before you hype it.

---

## Why bother?

Because "it passes the tests" and "it is correct" are different claims, and FizzBuzz is the smallest program where you can watch the gap.

Here's a bug that is wrong **only at n = 1001**:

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

## The setup

### 1. The spec: the definition, written the obvious way

[`src/Spec.antt`](src/Spec.antt). This is the part you have to trust, so it's short enough to agree with in five seconds:

```antt
fizzbuzz_spec n =
    cond (divisible n 3 && divisible n 5) fizzbuzz
        (cond (divisible n 3) fizz
            (cond (divisible n 5) buzz
                (number n)))
```

`divisible n k` is just `n % k == 0`. The answers form an enum (`fizz | buzz | fizzbuzz | number n`), not strings.

### 2. The implementation: never divides

[`src/FizzBuzz.antt`](src/FizzBuzz.antt). One counter cycles 0→1→2→0, another 0→1→2→3→4→0, and they alone decide what to say:

```antt
next3 c = cond (eqb c 2) 0 (suc c)
next5 c = cond (eqb c 4) 0 (suc c)

say n c3 c5 =
    cond (eqb c3 0)
        (cond (eqb c5 0) fizzbuzz fizz)
        (cond (eqb c5 0) buzz (number n))

go zero n c3 c5 = []
go (suc steps) n c3 c5 = say n c3 c5 ∷ go steps (suc n) (next3 c3) (next5 c5)

fizzbuzz_upto limit = go limit 1 1 1
```

`verify.sh` greps this file and fails if a `%`, `/` or `*` ever sneaks in.

### 3. The proof: a loop invariant

[`src/Proof.antt`](src/Proof.antt). The whole argument in one sentence: **the counters always equal `n mod 3` and `n mod 5`**, so whatever they say, the definition says too.

- `next3-mod`, `next5-mod`: one tick of a counter keeps it equal to `n mod k`. AnTT's `grind` proves each one in a single word.
- `say-spec`: with the counters in sync, `say` agrees with the spec in all four cases.
- `go-correct`: the loop invariant. Induction on the number of steps.
- `fizzbuzz-correct`: the theorem, started at `n = 1` with both counters at 1.

Termination is proven too: AnTT only accepts recursion that provably ends.

---

## Try to break it

[`bugs/`](bugs/) holds four sabotaged copies of the implementation. The spec, the proof and the theorem are untouched. Run `./verify.sh bugs` and watch every one get rejected:

| Bug | What's wrong | First bad output | How it dies |
|---|---|---|---|
| [01-off-by-one-reset](bugs/01-off-by-one-reset/) | the 3-counter resets one tick late | n = 3 | `grind` hands back a **counterexample** |
| [02-fizz-before-fizzbuzz](bugs/02-fizz-before-fizzbuzz/) | says Fizz without asking about 5 | n = 15 | `say-spec` no longer matches the spec |
| [03-loop-starts-at-zero](bugs/03-loop-starts-at-zero/) | the classic: the loop starts at 0, not 1 | the very first one | the theorem no longer lines up |
| [04-wrong-only-at-1001](bugs/04-wrong-only-at-1001/) | lies at exactly one number | n = 1001 | refused, **while every test still passes** |

Bug 01 doesn't just fail. The checker tells you exactly where:

```text
src/Proof.antt:13:15: NoProofFound: in `next3-mod`: … `grind`: the goal does not follow.
  The hypotheses hold, and the goal fails, where it asks for `next3 (n % 3) ≡ suc n % 3`,
  at `next3 (n % 3)` = `3`, `suc n % 3` = `0`, `n` = `2`, …
```

At `n = 2`, the counter goes to `3` when it should wrap to `0`. Found by the checker, not by a test.

Each bug's full verdict is saved next to it in `verifier-output.txt`.

---

## How hard was it checked?

- **No escape hatches.** No axioms, no holes, no `sorry`-style shortcuts. The project file allows none, and `antt report` lists `"assumed": []`.
- **From scratch.** `antt check --no-cache` re-checks everything, AnTT's standard library included, and trusts nothing from an earlier run.
- **Twice.** [`recheck-on-linux.sh`](recheck-on-linux.sh) runs `antt-core`, which rechecks the finished proof terms with AnTT's main kernel and with its separate, slower **"proved" kernel**. Its authors proved that the rules it applies are sound, though that proof doesn't cover the code around the rules and hasn't been published. Both kernels say `passed`, `axioms: none` ([output](outputs/linux-proved-kernel-recheck.txt)). AnTT's docs call this "a second check, though not an independent one".

---

## The fine print

Formal verification is only as honest as its caveats. Here are this project's:

- **This is not a compiled Rattle program.** It proves the *algorithm*, as a pure function in AnTT. Rattle's big promise, proofs that reach all the way down to the bytes of an x86 executable, needs the Rattle compiler. That build takes x86-64 Linux, 32 GiB of RAM and 4–6 hours, and this project skipped it. None of Rattle's compiler-level guarantees apply here.
- **Rattle's trust assumptions aren't even reached.** A compiled Rattle program would rest on its [threat model](https://github.com/anthropics/rattle/blob/main/rattle/docs/THREAT_MODEL.md): a trusted frontend, and an x86/Linux model whose match with real hardware is tested, not proved.
- **AnTT's "accepted" rests on** ([its trusted base](https://github.com/anthropics/rattle/blob/main/antt/README.md#trusted-base)):
  - its kernel;
  - its elaborator, which turns this text into the statement the kernel checks;
  - the Rust toolchain;
  - the `nat` native extension, which does natural-number arithmetic in Rust instead of in the kernel. That's why `antt report` marks the result `"clean": false`.
- **Research preview.** Neither Rattle nor AnTT is audited. AnTT's [soundness record](https://github.com/anthropics/rattle/blob/main/antt/docs/soundness-record.md) lists known ways to prove something false; its docs say they need made-up inputs, but they exist.
- **The spec is code too.** The proof shows the implementation matches `fizzbuzz_spec`. Whether `fizzbuzz_spec` *is* FizzBuzz is on you. That's why it's 20 lines.
- **"Every natural number"** means 0, 1, 2, …. FizzBuzz has no negative inputs.

---

## Run it yourself

You need git, [rustup](https://rustup.rs) and a C compiler. Tested on macOS (Apple Silicon). AnTT's authors test mainly on x86-64 Linux.

```sh
./verify.sh              # build AnTT, check the proof, print the theorem, run FizzBuzz to 100
./verify.sh bugs         # watch all four bugs get refused
./recheck-on-linux.sh    # optional, needs Docker: the second kernel
```

The first run clones Rattle at a pinned commit into `vendor/` (about 1 GB) and builds AnTT (8–15 minutes). After that a full check takes **under a second**. A passing run looks like [outputs/verify-output.txt](outputs/verify-output.txt).

"Running" FizzBuzz means AnTT evaluates `fizzbuzz_upto 100` and prints the list:

```text
number 1 ∷ number 2 ∷ fizz ∷ number 4 ∷ buzz ∷ fizz ∷ … ∷ number 98 ∷ fizz ∷ buzz ∷ []
```

## What's in here

| Path | |
|---|---|
| [`src/Spec.antt`](src/Spec.antt) | the definition, with `%` |
| [`src/FizzBuzz.antt`](src/FizzBuzz.antt) | the implementation: counters only |
| [`src/Proof.antt`](src/Proof.antt) | counter lemmas, the loop invariant, the theorem |
| [`src/Run.antt`](src/Run.antt) | FizzBuzz to 100, plus a 15-value check by plain computation |
| [`src/Lib.antt`](src/Lib.antt) | the module list |
| [`bugs/`](bugs/) | four sabotaged implementations and their verdicts |
| [`verify.sh`](verify.sh) | build, check, run |
| [`recheck-on-linux.sh`](recheck-on-linux.sh) | the second-kernel recheck, in a Linux container |
| [`outputs/`](outputs/) | saved output of a passing run and of the Linux recheck |
