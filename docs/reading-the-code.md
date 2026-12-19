# Codebase guide

Odysseus is a single Odin package split across six production files, two unit-test files, and small shell/C integration fixtures. CMake builds the package with `odin build src`, and `odin test src` compiles the same package with all `@(test)` procedures included.

## File overview

| File | Responsibility |
|---|---|
| [src/model.odin](../src/model.odin) | Core structs (`Metadata`, `Config`, `Step`, `Experiment`), input validation, path and shell-quoting helpers. |
| [src/main.odin](../src/main.odin) | Command-lifetime arena setup, CLI flag parsing (`parse_options`), and subcommand dispatch (`cli`). |
| [src/commands.odin](../src/commands.odin) | Mutant directory discovery (`collection_ids`) and replaying saved runs (`reproduce`). |
| [src/report.odin](../src/report.odin) | Result directory creation and input archiving (`run_single`), `result.json` and `report.md` writing (`save_report`). |
| [src/experiment.odin](../src/experiment.odin) | Experiment pipeline (`execute_experiment`), build/test phase (`build_and_test`), verdict logic (`classify_test`), and command recording (`step`). |
| [src/process_posix.odin](../src/process_posix.odin) | POSIX process execution (`run_command`), timeouts, `SIGINT`/`SIGTERM` handling, and process-group cleanup. |
| [src/model_test.odin](../src/model_test.odin), [src/process_test.odin](../src/process_test.odin) | Unit tests for classification, validation, argv ownership, timeouts, and process-group cleanup. |
| [tests/integration.sh](../tests/integration.sh), [tests/cancel.sh](../tests/cancel.sh) | End-to-end C/CMake/Git integration and signal-cancellation tests. |

## Execution flow

For a single run such as:

```sh
./build/odysseus run sort-return-zero --repo _deps/secp256k1 --revision v0.7.1
```

the call tree is direct and sequential:

```text
main
  cli                         initializes command arena; parses CLI options
    run_single                creates result dir; archives inputs
      execute_experiment      creates and defers cleanup of RESULT/work
        step -> run_command   resolve revision, clone, checkout
        build_and_test        baseline build & test in work/baseline-build
          step -> run_command configure -> build -> test executables
          classify_test       classify exit status and native log output
        step -> run_command   git apply --check -> git apply
        build_and_test        mutant build & test in work/mutant-build
      [defer removes RESULT/work before execute_experiment returns]
      save_report             writes result.json and report.md
    [defer destroys command arena before cli returns]
  os.exit(code)               exits 2 on error, 0 otherwise
```

Step-by-step data flow:

1. `parse_options` populates a `Config` struct and resolves paths with `absolute()`.
2. `run_single` loads `mutant.json`, `change.patch`, and optional `--test-patch`, creates a unique directory under `c.output`, archives the input files, and passes `&e` to `execute_experiment`.
3. `execute_experiment` initializes `e.outcome = "infrastructure-error"` and `e.original = "not run"`, creates `RESULT/work`, and registers a `defer` to remove `work/` on return.
4. `resolve-revision` runs in `c.repo` (read-only) to get a commit SHA. `clone` and `checkout` populate `work/source`, and all subsequent Git/CMake steps operate only on `work/source`.
5. If `--test-patch` was given, its archived copy (`test-improvement.patch`) is checked and applied before the baseline build.
6. `build_and_test(..., "original")` configures `work/baseline-build`, builds the selected targets, copies `CMakeCache.txt` and `compile_commands.json`, and runs each test binary via `step`.
7. If `status != "passed"`, `e.original` records the failure and `execute_experiment` returns early without applying the mutant.
8. Otherwise, `e.original = "passed"`, the archived `change.patch` is checked and applied, and `build_and_test(..., "mutant")` runs in a separate `work/mutant-build` directory. A `"passed"` mutant phase becomes `"survived"`.
9. The `defer` removes `RESULT/work` before returning. If cleanup fails, `e.outcome` is forced to `"infrastructure-error"`.
10. `run_single` calls `save_report(&e)`, prints the summary line, and returns `0` or `2`.

## Memory and resource ownership

| Resource | Lifetime / Owner | Notes |
|---|---|---|
| Strings, dynamic arrays, parsed JSON, report buffers | `cli`'s `mem.Dynamic_Arena` | Freed together when `cli` returns. In `run-all`, allocations accumulate across experiments until exit. |
| `Config` value copies (`c := e.config`) | Shallow struct copy | Slice headers point to arena-backed storage; treat shared config slices as read-only. |
| `Experiment` | Stack-owned in `run_single`, passed as `^Experiment` | Callees mutate fields directly through the pointer. |
| `Step.command` | Copied into arena inside `step()` | Prevents dangling pointers when callers pass stack-backed slice literals. |
| C-string `argv`, `cwd`, `log_path` | Local to `run_command` | Allocated before `fork()` and explicitly freed via `defer` after the child is reaped. |
| Log file descriptor and child PID | Local to `run_command` | Closed and reaped explicitly; arenas do not manage OS handles. |
| `RESULT/work` | `execute_experiment`'s `defer` | Always deleted before `save_report` runs. |
| Result directory and archived files | Durable on disk | Persist after process exit. |

## Process execution boundary

`run_command` in [src/process_posix.odin](../src/process_posix.odin) splits cleanly into three phases:

1. **Setup:** Converts `args`, `cwd`, and `log_path` to NUL-terminated C strings and opens the log file before `fork()`.
2. **Child:** Calls `setsid()` to start its own process group, changes directory with `chdir()`, redirects stdin to `/dev/null` and stdout/stderr to the log fd, and calls `execvp()`. Any setup or exec error exits immediately via `posix._exit(125)` to avoid running inherited exit handlers or post-fork allocations.
3. **Parent:** Polls every 10 ms for child exit (`waitid` with `WNOHANG | WNOWAIT`), timeout, or an atomic interrupt flag set by the `SIGINT`/`SIGTERM` handler. `WNOWAIT` keeps the child PID reserved until `kill(-pid, SIGKILL)` terminates any remaining members of the process group; `waitpid` then reaps the leader (retrying on `EINTR`).

## Failure paths

| Failure point | Behavior | Recorded state |
|---|---|---|
| Missing metadata/patch or unwritable output dir | `run_single` returns `2` immediately | Error on stderr; no report written. |
| Git or `--test-patch` failure | Early return from `execute_experiment`; `work/` cleaned up | `outcome = "infrastructure-error"`, `original = "not run"`. |
| Baseline configure/build/test failure | Stops before mutant patch is applied | `outcome = "infrastructure-error"`, `original` records phase status. |
| Mutant build failure | Stops before running mutant binaries | `outcome = "build-failed"`. |
| Mutant timeout | Kills process group and stops | `outcome = "timed-out"`. |
| Nonzero exit without `test condition failed:` | Treated conservatively as infrastructure failure | `outcome = "infrastructure-error"`. |
| Recognized `test condition failed:` after passing baseline | Classified as detection | `outcome = "detected"`. |
| Workspace deletion failure | Overrides any prior outcome | `outcome = "infrastructure-error"`, `cleanup` lists path. |

## Guidelines for changes

- Keep `result.json` struct field names in `src/model.odin` compatible with `schema = 1` so existing saved runs remain reproducible via `reproduce`.
- Keep verdict classification in `classify_test` (`src/experiment.odin`) rather than `save_report` (`src/report.odin`), and add a unit test in `src/model_test.odin` for any rule change.
- Run `odin check src -vet` and `ctest --test-dir build --output-on-failure` after edits.
