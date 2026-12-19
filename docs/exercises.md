# Exercises

Three short hands-on tasks to get familiar with Odysseus's test suite, C fixture, and mutant collection format. Run all commands from the repository root after building:

```sh
cmake -S . -B build
cmake --build build
```

## 1. Add a verdict unit test

Read `classify_test` in [src/experiment.odin](../src/experiment.odin). Notice how a process that prints a success marker while exiting nonzero is rejected rather than marked as passing.

Create a temporary test file `src/exercise_test.odin`:

```odin
package main

import "core:testing"

@(test)
exercise_nonzero_success_output :: proc(t: ^testing.T) {
    result := Command_Result{started=true, exit_code=2}
    outcome := classify_test(result, "no problems found\n")
    testing.expect_value(t, outcome, "infrastructure-error")
}
```

Run just that test:

```sh
odin test src -define:ODIN_TEST_THREADS=1 \
  -define:ODIN_TEST_NAMES=main.exercise_nonzero_success_output \
  -out:build/exercise-tests
```

Confirm it passes, then temporarily change `"infrastructure-error"` to `"passed"` and re-run to verify the test fails as expected. Remove `src/exercise_test.odin` (or keep the test) and run the full CTest suite:

```sh
ctest --test-dir build --output-on-failure
```

## 2. Create and close a gap in the C fixture

The small C fixture under `tests/fixture/` mirrors libsecp256k1's assertion format without libsecp256k1's build time. Copy it into an ignored directory under `results/` so the tracked fixture stays clean:

```sh
mkdir -p results/exercises/fixture
cp tests/fixture/CMakeLists.txt tests/fixture/tests.c tests/fixture/value.h \
  results/exercises/fixture/
cmake -S results/exercises/fixture -B results/exercises/build
cmake --build results/exercises/build --target tests --parallel 1
./results/exercises/build/bin/tests
```

Initially it prints `no problems found` and exits `0`. Edit `results/exercises/fixture/value.h`, then rebuild and run:

```sh
cmake --build results/exercises/build --target tests --parallel 1
./results/exercises/build/bin/tests
echo "exit status: $?"
```

- Set `#define VALUE 2` — prints `test condition failed: VALUE == 1` and aborts nonzero (detected).
- Set `#define VALUE 5` — prints `no problems found` and exits `0` (the fixture intentionally accepts `5` as a surviving mutant).

With `VALUE` still set to `5`, update `results/exercises/fixture/tests.c` to change `if (VALUE != 1 && VALUE != 5)` to `if (VALUE != 1)`. Rebuild and run: the assertion now fails. Restore `#define VALUE 1` in `value.h` and rebuild: the improved check passes on the original value and fails on `5`. Remove `results/exercises/` when done.

## 3. Run a custom mutant collection

Copy an existing mutant into an ignored collection directory under `results/`:

```sh
mkdir -p results/exercises/mutants/my-sort-failure
cp mutants/sort-return-zero/mutant.json \
  results/exercises/mutants/my-sort-failure/mutant.json
cp mutants/sort-return-zero/change.patch \
  results/exercises/mutants/my-sort-failure/change.patch
```

Edit `mutant.json` as desired, then list and run it with `--mutants` and a single `--target`:

```sh
./build/odysseus list --mutants results/exercises/mutants
./build/odysseus run my-sort-failure \
  --repo _deps/secp256k1 --revision v0.7.1 \
  --mutants results/exercises/mutants --output results/exercises/runs \
  --tests tests \
  --test-arg --iterations=1 \
  --test-arg --seed=00000000000000000000000000000001 \
  --test-arg --log=1 --test-arg --jobs=0 \
  --test-arg --target=pubkey_sort
```

Inspect the printed report directory with `./build/odysseus inspect <dir>`. To see how metadata validation behaves, temporarily clear the `"explanation"` string in your copied `mutant.json` and run `list --mutants results/exercises/mutants`: Odysseus exits `2` with an explicit error instead of silently skipping the entry. Remove `results/exercises/` when finished.
