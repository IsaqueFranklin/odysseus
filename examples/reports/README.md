# Example reports

Saved outputs from running the bundled mutants against libsecp256k1 **v0.7.1** (`1a53f4961f337b4d166c25fce72ef0dc88806618`). In all four runs, both `tests` and `noverify_tests` passed on the unmutated baseline and detected the injected fault via a native `CHECK` failure.

| Experiment | Report | Outcome |
|---|---|---|
| Always-equal public-key comparison | [cmp-always-equal](verified/cmp-always-equal-0966077312/report.md) | `detected` |
| Compressed output length 32 | [compressed-length-32](verified/compressed-length-32-5748702078/report.md) | `detected` |
| Sorting success return changed to zero | [sort-return-zero](verified/sort-return-zero-3040448414/report.md) | `detected` |
| Sorting mutant with focused `--test-patch` | [sort-return-zero (test patch)](verified/sort-return-zero-8427077850/report.md) | `detected` |

Each directory contains `report.md`, `result.json`, archived input patches (`mutant.json`, `change.patch`, and `test-improvement.patch` where used), step logs, and CMake build metadata. Local machine paths in these archived examples have been replaced with `/path/to/...` placeholders.

## Inspecting and replaying

From the repository root, inspect a report or replay it against your local libsecp256k1 `v0.7.1` checkout:

```sh
./build/odysseus inspect examples/reports/verified/sort-return-zero-8427077850
./build/odysseus reproduce examples/reports/verified/sort-return-zero-8427077850 \
  --repo _deps/secp256k1 --output results/replayed
```

`reproduce` reads the pinned commit, archived patches, and recorded CMake/test arguments directly from the saved directory. Pass `--repo` to point to a local checkout containing commit `1a53f4961f337b4d166c25fce72ef0dc88806618`.
