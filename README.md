# FizzBuzz, no modulo, checked against the definition for every n

A FizzBuzz that never divides: two rolling counters, no `%`, `/` or `*`. A machine-checked proof shows it says exactly what the plain definition of FizzBuzz says, **for every natural number, not only the ones a test tries**.

The proof is written in and checked by [AnTT](https://github.com/anthropics/rattle/tree/main/antt), the proof assistant behind Anthropic's [Rattle](https://github.com/anthropics/rattle) verified programming language. Both are a **research preview**, and AnTT's own docs list known soundness holes. Read "What is not proven" below before quoting this.

## The three pieces

**The specification** ([src/Spec.antt](src/Spec.antt)) is the definition, written the obvious way with `%`:

```antt
fizzbuzz_spec n =
    cond (divisible n 3 && divisible n 5) fizzbuzz
        (cond (divisible n 3) fizz
            (cond (divisible n 5) buzz
                (number n)))
```

Here `divisible n k` is `n % k == 0`. The answer is an enum (`fizz`, `buzz`, `fizzbuzz`, `number n`), not a string.

**The implementation** ([src/FizzBuzz.antt](src/FizzBuzz.antt)) never divides. A counter for 3 goes 0, 1, 2, 0, … and a counter for 5 goes 0, 1, 2, 3, 4, 0, …, and only the counters decide what to say:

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

**The theorem** ([src/Proof.antt](src/Proof.antt)):

```antt
fizzbuzz-correct : (limit : ℕ) → fizzbuzz_upto limit ≡ map fizzbuzz_spec (numbers 1 limit)
```

For every `limit`, the implementation's list equals the specification applied to 1, 2, …, limit. The proof's key step is the loop invariant: while `c3 = n mod 3` and `c5 = n mod 5`, the loop says what the specification says, and one step of each counter keeps that true.

## What is proven

- The theorem above, for **every** natural number `limit`, with no limit on size.
- **Termination:** AnTT accepts only structural recursion, so every function here is total. `go` counts its `steps` down to zero.
- **No escape hatches:** no axioms, no holes, no postulates. The project file allows none, and `antt report` lists `"assumed": []`.
- **No division:** `verify.sh` checks that the code in `src/FizzBuzz.antt` (comments aside) contains no `%`, `/` or `*`.
- **Checked from scratch:** `verify.sh` runs `antt check --no-cache`, which re-elaborates and re-checks everything, standard library included, with nothing taken from a cache.
- **Rechecked by a second kernel:** `recheck-on-linux.sh` runs `antt-core`, which rechecks the finished proof terms with AnTT's main kernel and with its "proved" kernel. That second kernel was itself verified, and it runs on Linux only. Both pass and report `axioms: none` ([outputs/linux-proved-kernel-recheck.txt](outputs/linux-proved-kernel-recheck.txt)). AnTT calls this "a second check, though not an independent one".

## What is not proven, and what the result rests on

- **This is not a compiled Rattle program.** The proof is about the algorithm as a pure function in AnTT. Rattle's headline guarantee (proofs that carry all the way down to the bytes of an x86 executable) needs the Rattle compiler. Building it needs x86-64 Linux, 32 GiB of RAM and 4–6 hours, so this project doesn't use it. None of Rattle's compiler-level guarantees apply here.
- **Rattle's own trust assumptions are not reached either.** Even a compiled Rattle program would rest on its [threat model](https://github.com/anthropics/rattle/blob/main/rattle/docs/THREAT_MODEL.md): a trusted frontend (source to MIR), and an x86/Linux model whose match with real hardware is tested, not proved.
- **What AnTT's "accepted" rests on** (see [its trusted base](https://github.com/anthropics/rattle/blob/main/antt/README.md#trusted-base)):
  - its fast kernel;
  - the elaborator turning this text into the intended statement;
  - the Rust toolchain;
  - the `nat` native extension, which does natural-number arithmetic in Rust instead of in the kernel. Because of this extension, `antt report` marks the result `"clean": false`.
- **Research preview.** Neither Rattle nor AnTT is security audited, and AnTT's [soundness record](https://github.com/anthropics/rattle/blob/main/antt/docs/soundness-record.md) lists known ways to prove a false statement. AnTT's docs say these need made-up texts or builds, but they exist.
- **The specification is code too.** The proof shows the implementation matches `fizzbuzz_spec`. Whether `fizzbuzz_spec` is FizzBuzz is for you to judge by reading those 20 lines.

## It catches bugs

Each folder in [bugs/](bugs/) holds a copy of `src/FizzBuzz.antt` with one deliberate bug. The specification, the proof and the theorem are untouched. `./verify.sh bugs` checks each copy and saves what the checker said in `verifier-output.txt`. All four are refused:

| Bug | The change | First wrong at | Refused because |
|---|---|---|---|
| [01-off-by-one-reset](bugs/01-off-by-one-reset/) | the 3-counter resets at 3, not 2 | n = 3 | `grind` finds a counterexample: at `n = 2`, `next3 (n % 3)` is `3` but `suc n % 3` is `0` |
| [02-fizz-before-fizzbuzz](bugs/02-fizz-before-fizzbuzz/) | says Fizz without asking about 5 | n = 15 | `say-spec` no longer matches the specification |
| [03-loop-starts-at-zero](bugs/03-loop-starts-at-zero/) | the loop starts at 0, not 1 | every position | the theorem's statement no longer matches `go limit 0 0 0` |
| [04-wrong-only-at-1001](bugs/04-wrong-only-at-1001/) | says Fizz at 1001, which is not a multiple of 3 | n = 1001 | `say-spec` fails. **The output for 1 to 100 is still perfect and the 15-value sanity check still passes. Only the proof catches it.** |

## Running it

You need git, [rustup](https://rustup.rs) and a C compiler. Tested on macOS (Apple Silicon); AnTT's authors test mainly on x86-64 Linux.

```sh
./verify.sh        # build AnTT, check the proof, print the theorem, compute FizzBuzz to 100
./verify.sh bugs   # check each buggy copy and show that it is refused
./recheck-on-linux.sh   # optional, needs Docker: recheck with AnTT's proved kernel
```

The first run clones Rattle at the pinned commit into `vendor/` (about 1 GB) and builds AnTT (about 8–15 minutes). After that a check takes under a second. [outputs/verify-output.txt](outputs/verify-output.txt) has the output of a passing run.

"Running" here means AnTT evaluates `fizzbuzz_upto 100` and prints the list: `number 1 ∷ number 2 ∷ fizz ∷ … ∷ buzz ∷ []`.

## Layout

| File | |
|---|---|
| `src/Spec.antt` | the definition of FizzBuzz, with `%` |
| `src/FizzBuzz.antt` | the implementation: counters, no `%`, `/` or `*` |
| `src/Proof.antt` | the counter lemmas, the loop invariant and the theorem |
| `src/Run.antt` | FizzBuzz to 100, and a 15-value check by plain computation |
| `bugs/` | four buggy implementations and what the checker said about each |
| `verify.sh` | build, check and run |
| `recheck-on-linux.sh` | the second check with the proved kernel, in a Linux container |
| `outputs/` | the output of a passing run, and of the Linux recheck |
