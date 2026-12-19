# Worked experiment

This walkthrough runs the bundled `sort-return-zero` mutant against libsecp256k1 `v0.7.1` and explains how to read the generated report.

## The mutant

`mutants/sort-return-zero/change.patch` modifies the final return statement of `secp256k1_ec_pubkey_sort` in `src/secp256k1.c:350`, changing `return 1;` to `return 0;`. Argument validation and sorting itself are left intact, testing whether the native test suite checks the function's return value rather than only inspecting the sorted array.

## Running the experiment

After following [installation and usage](install-and-use.md), run from the repository root:

```sh
./build/odysseus list
./build/odysseus run sort-return-zero --repo _deps/secp256k1 --revision v0.7.1
```

With the default workload, Odysseus builds and runs both `tests` and `noverify_tests` using one iteration, fixed seed `00000000000000000000000000000001`, `--log=1`, and `--jobs=0`. It clones `v0.7.1` into a private workspace, runs the baseline, applies `change.patch`, builds the mutated code in a fresh build directory, runs the same tests, removes the workspace, and writes a report directory under `results/`.

## Reading the output

A typical terminal summary looks like:

```text
sort-return-zero         detected               original=passed
  tests reported a native CHECK assertion failure
  report: /path/to/odysseus/results/sort-return-zero-<id>/report.md
```

Both baseline binaries pass. On the mutated build, both `tests` and `noverify_tests` abort with `SIGABRT` (signal 6, exit status 134) and print:

```text
src/tests.c:6660: test condition failed: secp256k1_ec_pubkey_sort(CTX, pks_ptr, 2) == 1
```

Because the baseline passed and the mutant triggered a recognized `test condition failed:` diagnostic, Odysseus records `Outcome: detected`.

To inspect the full report or replay the exact run:

```sh
./build/odysseus inspect results/sort-return-zero-<id>
./build/odysseus reproduce results/sort-return-zero-<id> --repo _deps/secp256k1
```

Inside the result directory you will find:

- `report.md` — summary of the patch, verdict, commands, assertion excerpts, and cleanup status
- `result.json` — machine-readable experiment record used by `reproduce`
- `01-*.log` through `13-*.log` — complete stdout/stderr for every Git, CMake, and test command
- `original-CMakeCache.txt`, `mutant-CMakeCache.txt`, and `*-compile_commands.json` — build configuration snapshots
- `mutant.json` and `change.patch` — archived copies of the inputs

Saved outputs from `v0.7.1` runs are available in [examples/reports/](../examples/reports/README.md).

## Next steps

- **Filter to a single test target:** Pass `--test-arg` options with `--target=pubkey_sort` as shown in [installation and usage](install-and-use.md#selecting-test-targets-and-arguments).
- **Analyze a survivor:** Follow the compiled / executed / checked workflow in [investigating survivors](investigating-survivors.md).
- **Test a separate test patch:** See [writing regression tests](contributing-tests.md) for an example using `--test-patch`.
