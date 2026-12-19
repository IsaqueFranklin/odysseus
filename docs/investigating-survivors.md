# Investigating survivors

A `survived` outcome means the mutated build passed the selected workload. Before writing a new test, reproduce the run from its saved result directory and verify why the mutant was not caught by working through three questions: was the code compiled, was it executed, and was its effect checked?

## 1. Was the changed code compiled?

- Verify in `report.md` and the step logs that the baseline passed and `change.patch` applied cleanly.
- Compare `original-CMakeCache.txt` and `mutant-CMakeCache.txt` for build type, compiler flags, and enabled modules.
- Check `mutant-compile_commands.json` to see which translation units were built. In libsecp256k1, `src/tests.c` includes `secp256k1.c` directly, so a separate entry for `secp256k1.c` is not needed for the test executable.
- Check whether the mutated code is guarded by `#ifdef VERIFY`, a specific backend, or an optional module (for example, code compiled only under `VERIFY` will not affect `noverify_tests`).
- Confirm the compiler did not optimize away the changed expression because its result is unused.

## 2. Was the code executed?

Check whether the workload actually reaches the mutated function. Narrow `--target` filters (for example, running only `utils` when testing a sorting mutant) or low iteration counts can skip the relevant path.

To confirm execution directly, build the mutated revision with debug symbols in a temporary directory and set a breakpoint with `lldb` or `gdb` using the same test arguments:

```sh
experiment=$(mktemp -d)
git clone --no-hardlinks _deps/secp256k1 "$experiment/source"
git -C "$experiment/source" checkout --detach 1a53f4961f337b4d166c25fce72ef0dc88806618

RESULT=/path/to/result-directory
# If the run used a test patch, apply it before change.patch:
# git -C "$experiment/source" apply "$RESULT/test-improvement.patch"
git -C "$experiment/source" apply "$RESULT/change.patch"

cmake -S "$experiment/source" -B "$experiment/build" \
  -DCMAKE_BUILD_TYPE=Debug -DSECP256K1_BUILD_TESTS=ON
cmake --build "$experiment/build" --target tests --parallel 1

lldb "$experiment/build/bin/tests"
# (lldb) breakpoint set --name secp256k1_ec_pubkey_sort
# (lldb) run --iterations=1 --seed=00000000000000000000000000000001 --log=1 --target=pubkey_sort
```

Remove `"$experiment"` when finished. If you collect compiler coverage, measure it on this exact mutant build rather than a differently configured binary.

## 3. Was the effect checked?

If the mutated code ran, trace how the test uses its result:

- Does the test ignore the return value or check only an unaffected output field?
- Does the test exercise the input class where behavior diverges?
- Is the mutation behaviorally equivalent for the supported API contract, or guarded by a redundant check?

Common reasons for survival include an overly narrow `--target` selection, too few iterations, an equivalent mutation, a disabled build configuration, or an actual missing assertion. Only a genuine gap in documented API behavior warrants a regression test.
