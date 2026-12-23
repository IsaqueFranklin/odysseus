# odysseus

A patch-based mutation testing harness for [libsecp256k1](https://github.com/bitcoin-core/secp256k1), written in Odin.

Odysseus evaluates explicit source patches against libsecp256k1's native test executables (`tests` and `noverify_tests`). Each run clones a committed revision into an isolated temporary workspace, verifies the unmutated baseline, applies a single patch, rebuilds from a clean build directory, and records the full logs and verdict.

The bundled mutants target **libsecp256k1 v0.7.1** (`1a53f4961f337b4d166c25fce72ef0dc88806618`). New experiments default to `--revision master`, and every configure enables the optional modules explicitly (ECDH, recovery, extrakeys, schnorrsig, musig, ellswift, and silentpayments). Recovery is off in upstream's own default. Pass `--revision v0.7.1` for the bundled collection; on that release the silentpayments flag is only a CMake warning.

## Getting started

You need Odin, Git, CMake (>= 3.20), Make, and a C compiler. See [docs/install-and-use.md](docs/install-and-use.md) for Linux/macOS setup, workload selection, and all CLI options.

Build the harness and run its test suite:

```sh
cmake -S . -B build
cmake --build build
ctest --test-dir build --output-on-failure
```

Clone libsecp256k1 into a separate checkout that contains `master` (Odysseus only reads committed state from this repository and never modifies it). A shallow clone of only the latest stable tag cannot resolve the default revision. The bundled patches below still pass `--revision v0.7.1`:

```sh
git clone https://github.com/bitcoin-core/secp256k1.git _deps/secp256k1
```

List the available mutants and run an experiment:

```sh
./build/odysseus list
./build/odysseus run sort-return-zero --repo _deps/secp256k1 --revision v0.7.1
```

To run the entire collection sequentially:

```sh
./build/odysseus run-all --repo _deps/secp256k1 --revision v0.7.1
```

Each run creates a unique directory under `results/` containing `report.md`, `result.json`, command logs, CMake metadata, and copies of the input patches, then removes the temporary source and build trees. You can view or replay any saved run:

```sh
./build/odysseus inspect results/<run-dir>
./build/odysseus reproduce results/<run-dir> --repo _deps/secp256k1
```

Use `--test-patch FILE` to apply a separate test patch to both the baseline and mutated builds. For full CLI usage and target filtering, see [docs/install-and-use.md](docs/install-and-use.md).

## Documentation

- [Installation and usage](docs/install-and-use.md) — dependencies, build steps, workload selection, and CLI flags
- [How it works](docs/how-it-works.md) — experiment pipeline, verdict rules, and process supervision
- [Worked experiment](docs/worked-experiment.md) — end-to-end walkthrough of `sort-return-zero`
- [Adding mutants](docs/adding-mutants.md) — mutant directory layout and patch workflow
- [Investigating survivors](docs/investigating-survivors.md) — checking compilation, execution, and assertions
- [Writing regression tests](docs/contributing-tests.md) — testing a patch with `--test-patch`
- [Codebase guide](docs/reading-the-code.md) — package layout, control flow, and memory ownership
- [Exercises](docs/exercises.md) — hands-on tasks for working with the harness
- [Comparison with bcore-mutation](docs/bcore-mutation.md) — differences in design and workflow
- [Example reports](examples/reports/README.md) — saved outputs from `v0.7.1` runs

## Notes

- **Trust boundary:** Temporary workspaces are isolated directories, not sandboxes. Only run trusted repositories and patches, as CMake, compilers, and test binaries execute arbitrary code.
- **Platform support:** Linux and macOS (POSIX). Windows is not supported.
- **Mutants:** Patches under `mutants/` inject intentional API faults to evaluate test sensitivity and are never meant to be shipped in libsecp256k1.

## License

MIT. See [LICENSE](LICENSE).
