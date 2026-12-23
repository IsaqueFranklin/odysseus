# How it works

Odysseus evaluates concrete source patches ("mutants") against libsecp256k1's native tests. Each mutant targets a single location and behavioral change—for example, changing the final `return 1;` in `secp256k1_ec_pubkey_sort` to `return 0;` without altering other return statements.

## Experiment pipeline

For each mutant, `odysseus run` executes the following sequence:

1. **Archive inputs:** Creates a unique result directory and copies `mutant.json`, `change.patch`, and (if given) `test-improvement.patch` into it.
2. **Isolate source:** Resolves `--revision` (default `master`, not `HEAD` and not the latest stable tag) to a full Git commit SHA, clones `--repo` with `--no-hardlinks --no-checkout` into `RESULT/work/source`, and detaches `HEAD` at that commit. Your source checkout is never modified.
3. **Apply test patch (optional):** If `--test-patch` was provided, verifies and applies it to `work/source` so both baseline and mutant share the same tests.
4. **Baseline build and test:** Configures a clean `work/baseline-build` tree with tests on and benchmarks, exhaustive tests, and ctime tests off. Optional modules are enabled explicitly (ECDH, recovery, extrakeys, schnorrsig, musig, ellswift, silentpayments); recovery is off in upstream's default, and silentpayments is only a warning on revisions that do not declare it. The requested targets (`tests`, `noverify_tests`, or both) are compiled and each binary runs with the recorded arguments.
5. **Baseline gate:** If any baseline step fails, the run stops immediately without applying the mutant.
6. **Apply mutant:** Runs `git apply --check` and `git apply` with the archived `change.patch`. Any patch mismatch stops the run as an infrastructure error.
7. **Mutant build and test:** Configures a separate clean `work/mutant-build` tree, builds the same targets, and runs the same commands. If compilation fails, no tests are executed.
8. **Cleanup and reporting:** Saves command logs, `CMakeCache.txt`, and `compile_commands.json`, deletes `RESULT/work`, and writes `report.md` and `result.json`. If workspace removal fails, the outcome is overridden to `infrastructure-error` with the leftover path noted for manual cleanup.

Using two separate clean build trees avoids stale executables or timestamp issues at the cost of extra compile time.

## Verdicts

| Outcome | Meaning |
|---|---|
| `detected` | Baseline passed; at least one mutant test binary exited nonzero with a `test condition failed:` diagnostic. |
| `survived` | Baseline and all selected mutant test binaries passed. |
| `build-failed` | Baseline passed; mutant compilation failed. No mutant tests were run. |
| `timed-out` | Baseline passed; mutant configure, build, or test execution exceeded its timeout. |
| `infrastructure-error` | Baseline failed, patch failed to apply, configure failed, executable was missing, process exited nonzero without a recognized assertion, run was interrupted, or I/O/cleanup failed. |

### Classification rules

- Baseline failures are recorded under `Original` and abort the run before mutation.
- When `--tests both` is used, both `tests` and `noverify_tests` run even if the first binary detects the mutant. An infrastructure error or timeout in either binary takes precedence over a detection in the other.
- A zero exit code alone does not count as passing. The output must include either `no problems found` (older libsecp256k1 format) or both `Total execution time:` and at least one ` PASSED (` line (`v0.7.1` format). Outputs containing `Unknown argument` or `Error: target` are rejected, preventing `--help` or `--list_tests` from passing a baseline.
- A nonzero exit counts as `detected` only when `test condition failed:` appears in the output. Unexplained crashes (such as a bare `SIGSEGV` or `SIGABRT` without a `CHECK` message) are classified as `infrastructure-error`.

### CLI exit codes

- `0` — Experiment completed with a valid outcome (`detected`, `survived`, `build-failed`, or `timed-out`).
- `2` — Invalid CLI input, baseline failure, interruption, or infrastructure error.

In `run-all`, Odysseus continues through valid outcomes and exits `2` at the end if any experiment hit an infrastructure error. If interrupted by `SIGINT` or `SIGTERM`, it stops starting further experiments and exits `2`.

## Source layout

- `src/main.odin` — CLI parsing and command dispatch
- `src/commands.odin` — mutant discovery (`list`) and replay (`reproduce`)
- `src/model.odin` — data structs, input validation, path and quoting helpers
- `src/experiment.odin` — sequential baseline, patch, and mutant pipeline
- `src/process_posix.odin` — POSIX process spawning, timeouts, and process-group cleanup
- `src/report.odin` — input archiving, `result.json`, and `report.md` generation
- `src/*_test.odin` — Odin unit tests
- `tests/` — C/CMake/Git integration and cancellation test fixtures

See [docs/reading-the-code.md](reading-the-code.md) for a detailed walkthrough of the implementation.

## Memory ownership and process supervision

Command-lifetime strings, arrays, and parsed JSON are allocated from a single `mem.Dynamic_Arena` initialized in `cli()` and destroyed on return. This keeps memory management simple for small collections, though very large `run-all` campaigns keep per-run allocations until exit. File descriptors, child processes, and temporary C-string copies in `run_command` are freed or closed explicitly.

External commands run through `fork`, `setsid`, `execvp`, and `waitid`/`waitpid` without invoking a shell. Standard output and error are redirected straight to the step's log file to avoid pipe deadlocks. Each child runs in its own session and process group; on timeout, `SIGINT`/`SIGTERM`, or normal exit, Odysseus kills the process group to clean up leftover descendants before reaping the leader. Exit code `125` is reserved for child setup or `execvp` failures.

Because cleanup relies on normal control flow and process groups, `SIGKILL`, power loss, or tools that daemonize into new sessions can leave behind processes or a `RESULT/work` directory that must be removed manually.
