# cmp-always-equal

Outcome: detected

Original: passed

**Report every public-key comparison as equal**

Location: `src/secp256k1.c:317 — secp256k1_ec_pubkey_cmp`

Replace the comparison result with zero so distinct public keys compare equal while serialization and validation still run.

## Interpretation

tests reported a native CHECK assertion failure

Verdicts apply only to the recorded build configuration and workload. Build failures and timeouts are reported separately from assertion detections.

## Inputs

- Repository: `/path/to/secp256k1`
- Resolved commit: `1a53f4961f337b4d166c25fce72ef0dc88806618`
- Selected executables: `both`
- Native arguments: `'--iterations=1' '--seed=00000000000000000000000000000001' '--log=1' '--jobs=0'`
- Separate test improvement: `false`
- Timeouts (setup / build / test): 60 / 180 / 60 seconds
- Cleanup: private source and both build trees discarded

## Concrete edit

```diff
diff --git a/src/secp256k1.c b/src/secp256k1.c
--- a/src/secp256k1.c
+++ b/src/secp256k1.c
@@ -314,7 +314,7 @@
             memset(out[i], 0, sizeof(out[i]));
         }
     }
-    return secp256k1_memcmp_var(out[0], out[1], sizeof(out[0]));
+    return 0;
 }
 
 static int secp256k1_ec_pubkey_sort_cmp(const void* pk1, const void* pk2, void *ctx) {
```

## Commands and logs

Each log captures combined stdout and stderr. Temporary source and build directories shown below are removed after the run.

### resolve-revision

- Log: [01-resolve-revision.log](01-resolve-revision.log)
- Exit: 0; signal: 0; timeout: false; infrastructure error: ``

```sh
cd '/path/to/secp256k1'
'git' 'rev-parse' '--verify' '--end-of-options' '1a53f4961f337b4d166c25fce72ef0dc88806618^{commit}'
```

### clone

- Log: [02-clone.log](02-clone.log)
- Exit: 0; signal: 0; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work'
'git' '-c' 'core.hooksPath=/dev/null' 'clone' '--quiet' '--no-hardlinks' '--no-checkout' '--' '/path/to/secp256k1' '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source'
```

### checkout

- Log: [03-checkout.log](03-checkout.log)
- Exit: 0; signal: 0; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work'
'git' '-c' 'core.hooksPath=/dev/null' '-C' '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source' 'checkout' '--detach' '1a53f4961f337b4d166c25fce72ef0dc88806618'
```

### original-configure

- Log: [04-original-configure.log](04-original-configure.log)
- Exit: 0; signal: 0; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source'
'cmake' '-S' '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source' '-B' '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/baseline-build' '-G' 'Unix Makefiles' '-DCMAKE_BUILD_TYPE=RelWithDebInfo' '-DSECP256K1_BUILD_TESTS=ON' '-DSECP256K1_BUILD_BENCHMARK=OFF' '-DSECP256K1_BUILD_EXHAUSTIVE_TESTS=OFF' '-DSECP256K1_BUILD_CTIME_TESTS=OFF' '-DCMAKE_EXPORT_COMPILE_COMMANDS=ON'
```

### original-build

- Log: [05-original-build.log](05-original-build.log)
- Exit: 0; signal: 0; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source'
'cmake' '--build' '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/baseline-build' '--parallel' '1' '--target' 'tests' 'noverify_tests'
```

### original-tests

- Log: [06-original-tests.log](06-original-tests.log)
- Exit: 0; signal: 0; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/baseline-build'
'/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/baseline-build/bin/tests' '--iterations=1' '--seed=00000000000000000000000000000001' '--log=1' '--jobs=0'
```

### original-noverify_tests

- Log: [07-original-noverify_tests.log](07-original-noverify_tests.log)
- Exit: 0; signal: 0; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/baseline-build'
'/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/baseline-build/bin/noverify_tests' '--iterations=1' '--seed=00000000000000000000000000000001' '--log=1' '--jobs=0'
```

### check-mutant

- Log: [08-check-mutant.log](08-check-mutant.log)
- Exit: 0; signal: 0; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source'
'git' 'apply' '--check' '--' '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/change.patch'
```

### apply-mutant

- Log: [09-apply-mutant.log](09-apply-mutant.log)
- Exit: 0; signal: 0; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source'
'git' 'apply' '--' '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/change.patch'
```

### mutant-configure

- Log: [10-mutant-configure.log](10-mutant-configure.log)
- Exit: 0; signal: 0; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source'
'cmake' '-S' '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source' '-B' '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/mutant-build' '-G' 'Unix Makefiles' '-DCMAKE_BUILD_TYPE=RelWithDebInfo' '-DSECP256K1_BUILD_TESTS=ON' '-DSECP256K1_BUILD_BENCHMARK=OFF' '-DSECP256K1_BUILD_EXHAUSTIVE_TESTS=OFF' '-DSECP256K1_BUILD_CTIME_TESTS=OFF' '-DCMAKE_EXPORT_COMPILE_COMMANDS=ON'
```

### mutant-build

- Log: [11-mutant-build.log](11-mutant-build.log)
- Exit: 0; signal: 0; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source'
'cmake' '--build' '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/mutant-build' '--parallel' '1' '--target' 'tests' 'noverify_tests'
```

### mutant-tests

- Log: [12-mutant-tests.log](12-mutant-tests.log)
- Exit: 134; signal: 6; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/mutant-build'
'/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/mutant-build/bin/tests' '--iterations=1' '--seed=00000000000000000000000000000001' '--log=1' '--jobs=0'
```

> /path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source/src/tests.c:6597: test condition failed: secp256k1_ec_pubkey_cmp(CTX, NULL, &pk2) < 0

### mutant-noverify_tests

- Log: [13-mutant-noverify_tests.log](13-mutant-noverify_tests.log)
- Exit: 134; signal: 6; timeout: false; infrastructure error: ``

```sh
cd '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/mutant-build'
'/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/mutant-build/bin/noverify_tests' '--iterations=1' '--seed=00000000000000000000000000000001' '--log=1' '--jobs=0'
```

> /path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312/work/source/src/tests.c:6597: test condition failed: secp256k1_ec_pubkey_cmp(CTX, NULL, &pk2) < 0

## Reproduce

```sh
'/path/to/odysseus/build/odysseus' reproduce '/path/to/odysseus/examples/reports/verified/cmp-always-equal-0966077312'
```

Replays this run using the pinned commit, archived patches, and recorded CMake/test arguments. Pass `--repo PATH` if the repository has moved. See `result.json`, `change.patch`, `mutant.json`, and the saved CMake files for full inputs.
