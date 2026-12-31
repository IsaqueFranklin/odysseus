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

**Objective:** discover previously unaddressed, actionable test coverage gaps
that can support meaningful upstream contributions, not maximize surviving
mutants. Prefer no candidates over redundant or poorly justified ones. Historical
or instructional mutants are not evidence of new contribution opportunities.

## Prerequisites

1. Locate the local `libsecp256k1` checkout (typically `_deps/secp256k1`) and
   resolve the target `--revision` to a commit SHA (Odysseus defaults to
   `master`; bundled mutants target `v0.7.1`). Check branch and working-tree
   status, and identify the canonical upstream repository and default branch.
2. Never edit `--repo` directly — Odysseus clones committed state only.
3. Complete Step 1 before authoring patches or spending resources compiling or
   executing candidates. After acceptance, verify `./build/odysseus` exists;
   if not, build it: `cmake -S . -B build && cmake --build build`.

## 1. Design High-Signal Mutants

### Meaning and actionability gate

Read the target production code, its definitions and callers, public contracts,
and corresponding tests before editing anything. Aim for **one concrete API or
behavioral fault per mutant**. Require all of the following:

- A clearly identifiable correctness, API, or defensive security invariant,
  supported by the documented contract or implementation and its callers.
  Keep work to defensive functional correctness, secure implementation, and
  interoperability; do not investigate cryptanalytic weaknesses or weaken
  cryptographic protections.
- A plausible implementation mistake or regression, preferably a localized
  modification or omission of existing code. Do not invent arbitrary input
  filters, replacement algorithms, or extra paths just to produce survivors.
- Demonstrable non-equivalence: identify a reachable, supported input or call
  sequence and the observable difference between original and mutated behavior.
  A changed expression or successful build alone is not evidence.
- A concrete reason the existing suite might miss that difference. Trace the
  relevant tests across the configured suite, not just the nearest assertion;
  consider other targets, later vectors, round trips, and build configurations.
- A focused, maintainable test improvement that checks the invariant using
  ordinary supported inputs, rather than recognizing the exact mutant patch.

Useful targets include documented return values, output initialization and
normalization, public argument handling, and error/cleanup paths within the
permitted scope. Reject equivalent or unreachable mutations, redundant checks,
formatting/comment edits, multi-fault patches, undefined behavior, and trivial
or artificial variations that add no meaningful coverage insight. A survivor is
not automatically useful, non-equivalent, or upstream-worthy. Do not fill a quota.

**Build awareness:** code guarded by `#ifdef VERIFY` affects `tests` only, not
`noverify_tests`. Odysseus explicitly enables optional modules (`ecdh`,
`recovery`, `extrakeys`, `schnorrsig`, `musig`, `ellswift`, `silentpayments`).

### Upstream novelty gate — before acceptance or execution

For each potential coverage gap, investigate current upstream information before
accepting it, generating `change.patch`, or compiling/running a mutated build:

1. Search upstream pull requests (open, closed, and merged), issues, recent
   commits on the default branch, and ongoing discussions, including relevant
   review threads and linked follow-ups. Inspect changes since the target
   revision as well as recent work: a gap at `v0.7.1` may already be fixed at
   upstream HEAD. A stale local checkout is not sufficient upstream evidence.
2. Use multiple searches combining affected function names, test names, the
   behavioral invariant, and plain-language descriptions of the suspected
   missing assertion or input case. Search semantic variants too: a different
   function name or patch spelling can describe the same gap. Record the actual
   queries, search scope, date, upstream HEAD SHA, and any access limitations.
3. Read relevant PR descriptions, affected production/test diffs, and pertinent
   comments or review discussions; inspect issue discussions and commit diffs
   too. Do not decide from titles, search snippets, or file overlap alone.
4. Compare the actual behavior covered: would the proposed or merged tests
   observe this same invariant violation, or would the implementation change
   eliminate the underlying gap? Record that comparison for each relevant hit.
   Reject an already-addressed gap even when its PR is still open or the local
   revision predates the fix. Do not reject merely because a PR touches the same
   function or module; retain a distinct invariant only with an explicit
   explanation. A closed, unmerged proposal is not automatically a fix: inspect
   its disposition and follow-ups. For partial overlap, consider only a clearly
   separated, still-unaddressed invariant.
5. Assign a screening decision separately from any eventual execution outcome:
   - **Accepted:** meaningful, non-equivalent, actionable, and no matching
     upstream coverage found in the documented investigation. This is a scoped,
     dated assessment, not proof that no related work exists anywhere.
   - **Rejected:** low-value, equivalent, redundant, or already addressed; record
     the reason and supporting references. Do not generate or execute it.
   - **Unverified:** upstream access failed, relevant diffs/discussions could
     not be inspected, or novelty/non-equivalence remains uncertain. Keep it as
     a lead, not an accepted candidate; do not generate or execute it until the
     uncertainty is resolved. Never claim it is novel.

Recheck this gate immediately before execution and before proposing an upstream
contribution; update the evidence if the invariant, target revision, or upstream
state has changed. Patch authoring and execution below apply only to accepted
candidates; existing survivors must also pass the gate before being presented
as new contribution opportunities.

### Deduplicate by behavioral invariant

Before acceptance, compare with current candidates, prior campaign records,
curated mutants, and rejected findings. Group by the contract, relevant input
class or call sequence, observable obligation, and missing test assertion — not
by patch text, operator, function name, or mutant ID. Use a stable finding ID for
that invariant and retain one best justified representative mutation. Different
syntactic edits exposing the same underlying gap are **one finding**, not new
contribution opportunities. Explain any genuinely independent invariant in the
same function; file overlap alone is not duplication.

### Required candidate evidence record

Maintain `<mutants-dir>/candidate-review.md` as a collection-root review ledger,
not as a mutant directory. Create it before accepting candidates; retain concise
rejection reasons and unverified leads there too so later searches do not repeat
known dead ends. Do not add unsupported fields to `mutant.json` or change the CLI
schema. Every accepted candidate must have a completed record containing:

- **Identity and scope:** finding/invariant ID, representative mutant ID, target
  commit SHA, production location, original expression and proposed edit, and
  the plausible human mistake or regression modeled.
- **Violated invariant:** the precise behavioral obligation and its contract or
  implementation/caller references (`path:line` at the recorded revision).
- **Non-equivalence evidence:** a reachable supported input/call sequence,
  expected original result, divergent mutated result, and code-path reasoning.
  Distinguish source-level evidence from executed validation; unsupported
  assumptions leave the candidate unverified.
- **Why tests might miss it:** named tests and configurations inspected, which
  input or observable assertion is missing, and why other tests do not already
  cover it. Label survival as a hypothesis until execution confirms it.
- **Upstream investigation:** canonical repository, checked date, target and
  current upstream SHAs, actual search queries/scopes (including no-result
  searches), PR/issue/discussion URLs and commit SHAs inspected. For each
  relevant hit, summarize the description/diff/discussion evidence and whether
  it addresses this same invariant; record access failures, not guessed results.
- **Novelty rationale and decision:** accepted/rejected/unverified, why the gap
  appears unaddressed within the investigated scope, and remaining limitations.
  An empty search result alone is not sufficient justification.
- **Deduplication:** prior records compared, equivalent candidate IDs grouped
  under this finding, and why any neighboring findings are behaviorally distinct.
- **Practical test improvement:** proposed native test location, supported input
  case, precise assertion, and why it is deterministic, focused, maintainable,
  and suitable for upstream. Record the planned original-pass/mutant-fail check;
  do not claim it was run until there are logs.

Missing evidence blocks acceptance and execution. Update the record with actual
commands, configurations, result paths, and verdicts as the workflow proceeds;
keep screening decisions separate from Odysseus execution outcomes.

## 2. Author `mutant.json` and `change.patch`

Only proceed with accepted, deduplicated candidates whose evidence records are
complete. Follow [docs/adding-mutants.md](../../../docs/adding-mutants.md)
for the exact directory and metadata format:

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

### Required per-mutant rationale (`README.md`)

Every generated mutant must also contain `<mutants-dir>/<id>/README.md`, beside
`mutant.json` and `change.patch`. Write it before executing or delivering the
mutant; a collection-level ledger or chat summary alone does not satisfy this
requirement. Keep it brief: one or two sentences per item, plus concrete source
and upstream references. Use this outline, with the violated invariant first:

```markdown
# <mutant-id>: <short title>

- **Violated invariant:** State the precise behavioral obligation, the expected
  original behavior, and how the mutation breaks it. Cite the contract or source.
- **Mutation and plausibility:** Target commit SHA, production location, original
  expression and edit, and the plausible implementation mistake modeled.
- **Non-equivalence:** Supported input or call sequence and the observable
  original-versus-mutated difference; explain why that path is reachable.
- **Why tests might miss it:** Tests/configurations inspected and the missing
  input case or assertion. Mark survival as a hypothesis until executed.
- **Upstream investigation:** Checked date and upstream HEAD SHA, search scope,
  and inspected PR/issue/discussion URLs and commit SHAs. Briefly explain whether
  relevant hits address this same invariant; disclose access limitations.
- **Novelty and decision:** Screening decision and why the gap appears
  unaddressed within the investigated scope, including remaining uncertainty.
- **Deduplication:** Finding/invariant ID, prior findings compared, and related
  mutant IDs grouped under the same gap or distinguished from it.
- **Practical test improvement:** Native test location, supported input, and
  exact assertion proposed to cover the invariant without recognizing the patch.
- **Validation status:** What was actually run, commands/configuration and result
  references, and whether the improved test passed on the original and failed on
  the mutant. Explicitly mark unexecuted checks as planned, not verified.
```

Link to the corresponding entry in `../candidate-review.md` for full evidence,
but answer every item in the README itself; do not substitute a link for the
invariant or its justification. Keep the README and ledger consistent when
upstream evidence, screening decisions, or execution results change. This file
is explanatory documentation, not part of `change.patch` or a new metadata field.

## 3. Run and Read the Verdict

Recheck acceptance and the upstream evidence before running; do not execute
rejected, duplicate, or unverified candidates. Run an accepted mutant with
Odysseus (unless the user asked only to author the patch):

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
[docs/investigating-survivors.md](../../../docs/investigating-survivors.md)
and check all three questions:

1. **Was it compiled?** Check `mutant-CMakeCache.txt`,
   `mutant-compile_commands.json`, and `#ifdef` guards (`src/tests.c` includes
   `secp256k1.c` directly).
2. **Was it executed?** Confirm `--target` and `--iterations` actually reach
   the mutated line (re-run with the full default suite if a narrow target
   missed it, or confirm with `lldb`/`gdb` on a Debug build).
3. **Was the effect checked?** Distinguish an equivalent mutation or redundant
   check from a genuine gap in documented API behavior, and report the evidence
   clearly to the user.

After these checks, refresh the upstream novelty investigation using the exact
observed gap; survival may reveal a different invariant from the original
hypothesis. Re-screen and deduplicate that invariant before further candidate
execution or reporting it as actionable. If upstream already addresses it,
retain the execution evidence but reject it as a new contribution opportunity.
If upstream cannot be checked, mark novelty unverified even if survival is real.

For an actionable survivor, validate the focused test improvement separately
from `change.patch`, following
[docs/contributing-tests.md](../../../docs/contributing-tests.md). Show that
the test passes on the original implementation and fails on the mutant at the
intended assertion, with the same workload and build configuration. A proposed
but unexecuted test is not a validated improvement. Before proposing it upstream,
check current upstream state again and verify the test on the current unmutated
upstream revision too; an old-revision survivor alone is not an upstream gap.

### Report findings, not survivor volume

Report one finding per behavioral invariant with its representative mutant,
completed evidence record, upstream references and screening date, actual
execution outcome, validated test improvement (or what remains unexecuted), and
limitations. Keep rejected overlaps, duplicates, and unverified leads separate
from accepted findings. Distinguish candidates from confirmed coverage gaps;
do not report build failures, timeouts, or missing execution as survivors.

If nothing passes all gates, report **no accepted novel candidates**, summarize
why (for example, existing upstream coverage or unavailable evidence), and stop.
Do not manufacture replacements or inflate a contribution count with syntactic
variants. A small number of well-supported improvements, including zero, is the
intended outcome.
