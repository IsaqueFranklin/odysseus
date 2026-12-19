# Writing regression tests

When an investigated survivor reveals a real gap in libsecp256k1's test coverage, validate the fix using a separate tests-only patch passed via `--test-patch`.

Keep the two patches separate throughout:

- **Mutant (`mutants/<id>/change.patch`):** the production fault used for evaluation.
- **Test patch (`--test-patch FILE`):** the minimal native `CHECK` addition, applied identically to both the baseline and mutated builds.

A valid regression test should satisfy both sides of the check:

```text
original implementation + test patch -> passes
mutated implementation  + test patch -> fails on the intended CHECK assertion
```

Prefer minimal, deterministic assertions using ordinary inputs inside an existing test function. Before proposing a test upstream, also run libsecp256k1's full test suite on the unmutated code with your test patch applied, and submit only the clean test diff along with the contract behavior it covers.

## Example using `--test-patch`

The repository includes [examples/test-improvements/sort-return-value.patch](../examples/test-improvements/sort-return-value.patch) as a concrete demonstration of the `--test-patch` workflow. It adds a `CHECK` on `secp256k1_ec_pubkey_sort` inside `test_sort_helper` and registers a focused target `sort_return_value_regression` that calls `test_sort()`.

*(Note: upstream `pubkey_sort` already checks the return value in `test_sort_api`, so `sort-return-zero` is already caught by the default suite. This patch exists solely to illustrate the two-patch workflow.)*

Run it against `sort-return-zero`:

```sh
./build/odysseus run sort-return-zero \
  --repo _deps/secp256k1 --revision v0.7.1 \
  --test-patch examples/test-improvements/sort-return-value.patch \
  --test-arg --iterations=1 \
  --test-arg --seed=00000000000000000000000000000001 \
  --test-arg --log=1 --test-arg --jobs=0 \
  --test-arg --target=sort_return_value_regression
```

Odysseus applies `sort-return-value.patch` first, builds and runs both `tests` and `noverify_tests` on the unmutated library, then applies `change.patch`, rebuilds, and runs the same target. Both mutant binaries fail at the new assertion (`src/tests.c:6632: test condition failed: secp256k1_ec_pubkey_sort(CTX, pk_test, n_pk) == 1`).

Both `test-improvement.patch` and `change.patch` are copied into the result directory, so `odysseus reproduce` replays the exact run even if the original files change later.
