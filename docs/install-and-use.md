# Installation and usage

## Prerequisites

Odysseus is written in Odin using only the standard library. Building the harness and running libsecp256k1 experiments requires:

- Odin (tested with `dev-2026-08:8412dc37a`)
- Git
- CMake >= 3.20
- Make
- A C compiler (Clang or GCC)

### Ubuntu

```sh
sudo apt update
sudo apt install git cmake make clang build-essential
```

### Fedora

```sh
sudo dnf install git cmake make clang gcc glibc-devel
```

On Linux, download an AMD64 or ARM64 release from the [Odin installation page](https://odin-lang.org/docs/install/), extract the full archive (keeping `odin`, `base/`, `core/`, and `vendor/` together), and add it to `PATH`:

```sh
export PATH="$HOME/tools/Odin:$PATH"
odin version
cmake --version
```

### macOS

Install the Xcode Command Line Tools (if not already present), then install Odin, CMake, and Git with Homebrew:

```sh
xcode-select --install
brew install odin cmake git
odin version
```

An official Odin release archive can also be used instead of Homebrew.

## Building and testing

From the repository root:

```sh
cmake -S . -B build
cmake --build build
ctest --test-dir build --output-on-failure
```

To run only the Odin type-check and unit tests:

```sh
odin check src
odin test src -define:ODIN_TEST_THREADS=1 -out:build/unit-tests
```

The CTest suite runs Odin unit tests alongside C/CMake/Git integration and signal-cancellation tests. All fixture tests run locally without network access and disable Git commit signing only for their temporary fixture commits.

## Setting up libsecp256k1

Clone libsecp256k1 into a separate checkout (or reuse an existing local clone). The default revision is `master`, so that checkout must contain the `master` ref. The bundled mutants were written against `v0.7.1` and still need that revision explicitly:

```sh
git clone https://github.com/bitcoin-core/secp256k1.git _deps/secp256k1
./build/odysseus list
./build/odysseus run-all --repo _deps/secp256k1 --revision v0.7.1
```

Odysseus reads only the specified committed revision from `--repo`; working-tree edits and untracked files in your checkout are ignored and untouched. A shallow clone of only `v0.7.1` cannot resolve the default `master` revision. Omit `--revision` (or pass `--revision master`) when the experiment should follow upstream master. `based_on` in `mutant.json` is informational and other revisions may not match the patch context.

`--cmake-arg` values are appended after the built-in configure flags and can override them. Those built-in flags keep benchmarks, exhaustive tests, and ctime tests off, and enable every optional module explicitly:

- `-DSECP256K1_ENABLE_MODULE_ECDH=ON`
- `-DSECP256K1_ENABLE_MODULE_RECOVERY=ON` (upstream default is OFF)
- `-DSECP256K1_ENABLE_MODULE_EXTRAKEYS=ON`
- `-DSECP256K1_ENABLE_MODULE_SCHNORRSIG=ON`
- `-DSECP256K1_ENABLE_MODULE_MUSIG=ON`
- `-DSECP256K1_ENABLE_MODULE_ELLSWIFT=ON`
- `-DSECP256K1_ENABLE_MODULE_SILENTPAYMENTS=ON` (CMake warns and ignores this on revisions that do not declare the option, including v0.7.1)

## Selecting test targets and arguments

Use `--tests` to choose which libsecp256k1 test binaries to build and run:

- `both` (default) — runs `tests` (with `VERIFY` enabled) and `noverify_tests`
- `tests` — runs only `tests`
- `noverify_tests` — runs only `noverify_tests`

If a requested target cannot be built, the baseline fails and the experiment stops.

By default, Odysseus passes the following `v0.7.1` arguments to each test binary:

```text
--iterations=1 --seed=00000000000000000000000000000001 --log=1 --jobs=0
```

One iteration with a fixed seed keeps runs fast and deterministic. To customize native arguments, pass `--test-arg ARG` repeatedly (one argv element per flag, with no shell splitting). Specifying `--test-arg` replaces all defaults, so include your desired iteration count, seed, and `--log=1`:

```sh
./build/odysseus run sort-return-zero --repo _deps/secp256k1 --revision v0.7.1 \
  --tests both \
  --test-arg --iterations=1 \
  --test-arg --seed=00000000000000000000000000000001 \
  --test-arg --log=1 --test-arg --jobs=0 \
  --test-arg --target=pubkey_sort
```

In libsecp256k1 `v0.7.1`, `--target` can be repeated to filter individual tests or modules. Available target names are defined in upstream `src/tests.c` and `src/unit_test.c` (or by running `build/bin/tests --list_tests` on a standalone build). Keep `--log=1` enabled so Odysseus can verify passed test output, and do not pass `--list_tests` as an experiment workload.

## Additional CLI options

Run `./build/odysseus --help` for a summary of all commands and flags.

```sh
./build/odysseus run cmp-always-equal --repo _deps/secp256k1 --revision v0.7.1 \
  --build-timeout 300 --test-timeout 60 \
  --cmake-arg -DCMAKE_BUILD_TYPE=Debug
```

- `--mutants DIR` — mutant collection directory (default `./mutants`)
- `--output DIR` — root directory for result subdirectories (default `./results`)
- `--test-patch FILE` — patch applied to both baseline and mutant checkouts before building
- `--cmake-arg ARG` — extra CMake configure argument, repeatable; appended after defaults for both halves
- `--setup-timeout SEC` — per-command Git timeout in seconds (default `60`)
- `--build-timeout SEC` — per-step configure/build timeout in seconds (default `180`)
- `--test-timeout SEC` — per-binary test timeout in seconds (default `30`)

Timeouts must be positive integers between `1` and `86400`. libsecp256k1 builds always use Unix Makefiles with `--parallel 1`.

Result directories can be large because full stdout/stderr logs are saved without truncation. Saved `CMakeCache.txt` and `compile_commands.json` files also contain local paths and toolchain details, so review them before sharing.

## Inspecting and reproducing runs

```sh
./build/odysseus inspect results/<run-dir>
./build/odysseus reproduce results/<run-dir> --repo /path/to/secp256k1 --output results/replayed
```

`inspect` prints the saved `report.md`. `reproduce` creates a new run using the archived `change.patch`, `test-improvement.patch` (if present), pinned commit SHA, test arguments, and CMake flags from `result.json`. Editing the original files under `mutants/` afterward does not affect replay. The repository passed via `--repo` must contain the pinned commit.
