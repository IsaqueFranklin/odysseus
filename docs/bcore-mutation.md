# Comparison with bcore-mutation

[bcore-mutation](https://github.com/brunoerg/bcore-mutation) is a Rust mutation-testing tool for Bitcoin Core and libsecp256k1 with automatic mutant generation (`mutate`), SQLite-backed run tracking, and parallel analysis (`analyze`).[1] Odysseus takes a narrower approach: manually authored unified diffs, sequential runs, fresh build directories per phase, and no external database or generator.

*(Note: the `bcore-mutation` commands and notes below are derived from its upstream README and Rust source [1]–[4]; recheck `--help` against your installed version before running.)*

## Bounded libsecp256k1 example in bcore-mutation

If you have `bcore-mutation` installed (e.g., via `cargo install bcore-mutation`), you can target the same region of `src/secp256k1.c` used by `mutants/sort-return-zero` from a **disposable** libsecp256k1 `v0.7.1` checkout (serial analysis edits and restores files in place [4]):

```sh
cmake -S . -B build -DSECP256K1_BUILD_TESTS=ON \
  -DSECP256K1_BUILD_EXHAUSTIVE_TESTS=OFF \
  -DSECP256K1_BUILD_CTIME_TESTS=OFF \
  -DSECP256K1_BUILD_BENCHMARK=OFF
cmake --build build --target tests noverify_tests --parallel 1
ctest --test-dir build -N -R '^secp256k1_(noverify_)?tests$'
ctest --test-dir build --output-on-failure -R '^secp256k1_(noverify_)?tests$'

bcore-mutation mutate --project secp256k1 --sqlite mutation.db \
  --file src/secp256k1.c --range 347 350

# Replace RUN_ID with the ID printed by mutate:
bcore-mutation analyze --project secp256k1 --sqlite mutation.db \
  --run-id RUN_ID --timeout 300 \
  --command "cmake --build build --target tests noverify_tests --parallel 1 && ctest --test-dir build --output-on-failure -R '^secp256k1_(noverify_)?tests$'"
```

The CTest regex matches the test names registered in libsecp256k1 `v0.7.1`'s [`src/CMakeLists.txt`](https://github.com/bitcoin-core/secp256k1/blob/v0.7.1/src/CMakeLists.txt).[5] Check `ctest -N` if using another revision.

## Key differences

| Area | bcore-mutation | Odysseus |
|---|---|---|
| Mutant creation | Automatic AST/line mutation generation (`mutate` stage) [1] | Explicit hand-written `change.patch` files |
| Storage & execution | SQLite database, optional parallel worker worktrees, coverage filtering, scoring gates [1] | Flat result directories (`report.md` + `result.json`), sequential runs |
| Build isolation | Incremental rebuilds in the checkout (or worker worktrees) [3][4] | Fresh Git clone and separate clean baseline/mutant CMake build trees per mutant |
| Outcome classification | Marks a mutant killed on any non-success command result, including timeouts or non-assertion failures [4] | Separates `detected` (`test condition failed:`), `build-failed`, `timed-out`, `survived`, and `infrastructure-error` |

Practical notes when using `bcore-mutation` with libsecp256k1:

- Pass `--project secp256k1` to both `mutate` and `analyze` (the default project is `bitcoin-core`). `--test-only` mutates test files rather than selecting which tests run.[1][2]
- Always join build and test commands with `&&` in `--command` so a failed build cannot execute a stale binary.
- Without `--command`, `bcore-mutation`'s default secp256k1 command runs `rm -rf build && cmake -B build && cmake --build build -j $(nproc)` followed by the full CTest suite [3], which deletes an existing `build/` directory and uses Linux's `nproc`.

## References

- [1] https://raw.githubusercontent.com/brunoerg/bcore-mutation/main/README.md
- [2] https://raw.githubusercontent.com/brunoerg/bcore-mutation/main/src/main.rs
- [3] https://raw.githubusercontent.com/brunoerg/bcore-mutation/main/src/commands.rs
- [4] https://raw.githubusercontent.com/brunoerg/bcore-mutation/main/src/analyze.rs
- [5] https://raw.githubusercontent.com/bitcoin-core/secp256k1/v0.7.1/src/CMakeLists.txt
