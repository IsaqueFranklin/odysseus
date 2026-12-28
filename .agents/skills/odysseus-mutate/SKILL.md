---
name: odysseus-mutate
description: >-
  Generate high-signal libsecp256k1 mutation patches, run them with the Odysseus
  CLI, and triage surviving mutants. Use when the user asks to create mutants
  for libsecp256k1, evaluate test sensitivity with Odysseus, or investigate a
  survived mutant.
---

# Odysseus Mutation Workflow

Use Odysseus (`./build/odysseus`) as the deterministic evaluation oracle for
`libsecp256k1` mutations. Keep the `--repo` checkout untouched and generate all
patches from a throwaway clone.

## Prerequisites

1. Verify `./build/odysseus` exists; if not, build it:
   `cmake -S . -B build && cmake --build build`
2. Locate the local `libsecp256k1` checkout (typically `_deps/secp256k1`) and
   confirm the target `--revision` (Odysseus defaults to `master`; bundled
   mutants target `v0.7.1`).
3. Never edit `--repo` directly — Odysseus clones committed state only.

## 1. Design High-Signal Mutants

Read the target `libsecp256k1` production code and its corresponding tests
before editing anything. Aim for **one concrete API or behavioral fault per
mutant**:

- **High-signal targets:** return values (`1` vs `0`), argument and range
  validation (`ARG_CHECK`, length/overflow/zero checks), edge cases (zero
  scalar, point at infinity, invalid parity or prefix), output normalization,
  and error/cleanup paths.
- **Avoid:** equivalent mutations (dead code, redundant guards, internal
  optimizations that preserve observable API behavior), formatting/comment
  edits, or multi-fault patches.
- **Build awareness:** code guarded by `#ifdef VERIFY` affects `tests` only,
  not `noverify_tests`. Odysseus explicitly enables optional modules (`ecdh`,
  `recovery`, `extrakeys`, `schnorrsig`, `musig`, `ellswift`,
  `silentpayments`).

## 2. Author `mutant.json` and `change.patch`

Follow [docs/adding-mutants.md](../../../docs/adding-mutants.md) for the exact
directory and metadata format:

- Use a separate directory (e.g., `tmp-mutants/<id>/`) with `--mutants` for
  exploratory campaigns. Only write into `mutants/` when adding to the curated
  collection.
- Mutant IDs must be lowercase ASCII (`[a-z0-9_-]`, no leading `.`).
- Generate `change.patch` from a throwaway clone at the exact target commit:
  1. `tmp=$(mktemp -d)`
  2. `git clone --quiet --no-hardlinks --no-checkout <repo> "$tmp/src"`
  3. `git -C "$tmp/src" checkout --detach <rev>`
  4. Make the single production edit, then export:
     `git -C "$tmp/src" diff -- src/... > <mutants-dir>/<id>/change.patch`
  5. Remove `"$tmp"` afterward.
- **Strict boundary:** `change.patch` must modify production code only — never
  test files (`src/tests*.c`), `CMakeLists.txt`, or `CHECK` assertions.
- Write `<mutants-dir>/<id>/mutant.json` with nonempty `title`, `location`,
  `explanation`, and optional `based_on` (include the resolved commit SHA).

## 3. Run and Read the Verdict

Run the mutant with Odysseus (unless the user asked only to author the patch):

```sh
./build/odysseus run <id> \
  --repo <repo> --revision <rev> \
  --mutants <mutants-dir>
```

- When filtering with `--target`, remember that `--test-arg` **replaces** all
  default arguments — pass the full set including `--log=1`:
  `--test-arg --iterations=1 --test-arg --seed=00000000000000000000000000000001 --test-arg --log=1 --test-arg --jobs=0 --test-arg --target=<name>`
- Read `result.json` and `report.md` in the result directory printed by
  Odysseus.

Handle each `outcome`:

- `infrastructure-error` / `build-failed` / `timed-out`: inspect the failing
  step log, fix patch context, syntax, or workload, and re-run.
- `detected`: the native test suite caught the fault via `test condition failed:`.
- `survived`: proceed to Step 4 before reporting a test gap.

## 4. Triage Survivors

Never treat a `survived` result as a confirmed missing test without verifying
why it passed. Read
[docs/investigating-survivors.md](../../../docs/investigating-survivors.md) and
check all three questions:

1. **Was it compiled?** Check `mutant-CMakeCache.txt`,
   `mutant-compile_commands.json`, and `#ifdef` guards (`src/tests.c` includes
   `secp256k1.c` directly).
2. **Was it executed?** Confirm `--target` and `--iterations` actually reach
   the mutated line (re-run with the full default suite if a narrow target
   missed it, or confirm with `lldb`/`gdb` on a Debug build).
3. **Was the effect checked?** Distinguish an equivalent mutation or redundant
   check from a genuine gap in documented API behavior, and report the evidence
   clearly to the user.
