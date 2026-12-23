#!/bin/sh
# Real Git + CMake + C executables. No simulated build/test responses.
set -eu
exe=$1
project=$2
scratch=$(mktemp -d "${TMPDIR:-/tmp}/odysseus-integration.XXXXXX")
trap 'if [ "${KEEP_FIXTURE:-0}" = 0 ]; then rm -rf "$scratch"; else printf "Fixture kept: %s\n" "$scratch"; fi' EXIT HUP INT TERM
repo="$scratch/repo with spaces"
collection="$scratch/mutants"
mkdir -p "$repo" "$collection"
cp "$project/tests/fixture/"* "$repo/"
git -C "$repo" init -q -b master
git -C "$repo" add .
git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm initial
make_mutant() {
    mkdir -p "$collection/$1"
    printf '%s\n' '{"title":"Change fixture result","location":"value.h:1","explanation":"A small native control-flow fixture, not cryptographic code."}' > "$collection/$1/mutant.json"
    printf '%s\n' 'diff --git a/value.h b/value.h' '--- a/value.h' '+++ b/value.h' '@@ -1 +1 @@' '-#define VALUE 1' "+#define VALUE $2" > "$collection/$1/change.patch"
}
run() { "$exe" run "$1" --repo "$repo" --mutants "$collection" --output "$scratch/$2" ${3+"$3"} ${4+"$4"}; }
report() { printf '%s\n' "$scratch/$1/"*/report.md; }
expect_infra() {
    if "$@"; then printf '%s\n' 'FAIL: expected exit 2'; exit 1; else code=$?; test "$code" = 2; fi
}
make_mutant detected 2
run detected detected
r=$(report detected)
grep -q 'Outcome: detected' "$r"
grep -q 'Original: passed' "$r"
grep -q 'master\^{commit}' "$r"
grep -q -- '-DSECP256K1_ENABLE_MODULE_ECDH=ON' "$r"
grep -q -- '-DSECP256K1_ENABLE_MODULE_RECOVERY=ON' "$r"
grep -q -- '-DSECP256K1_ENABLE_MODULE_EXTRAKEYS=ON' "$r"
grep -q -- '-DSECP256K1_ENABLE_MODULE_SCHNORRSIG=ON' "$r"
grep -q -- '-DSECP256K1_ENABLE_MODULE_MUSIG=ON' "$r"
grep -q -- '-DSECP256K1_ENABLE_MODULE_ELLSWIFT=ON' "$r"
grep -q -- '-DSECP256K1_ENABLE_MODULE_SILENTPAYMENTS=ON' "$r"
test ! -d "$(dirname "$r")/work"
test -z "$(git -C "$repo" status --porcelain)"
printf '%s\n' 'PASS: baseline, detection, cleanup, checkout unchanged'

# CLI tracer: this initially fails until list/inspect/reproduce are implemented.
"$exe" list --mutants "$collection" > "$scratch/list.txt"
grep -q 'detected' "$scratch/list.txt"
"$exe" inspect "$(dirname "$r")" > "$scratch/inspect.txt"
cmp "$r" "$scratch/inspect.txt"
"$exe" reproduce "$(dirname "$r")" --output "$scratch/reproduced"
grep -q 'Outcome: detected' "$(report reproduced)"
printf '%s\n' 'PASS: list, inspect, pinned reproduction'

make_mutant build-failed invalid_symbol
run build-failed broken
r=$(report broken)
grep -q 'Outcome: build-failed' "$r"
# No original executable may be reused after the mutant build fails.
test ! -e "$(dirname "$r")/13-mutant-tests.log"
! grep -q '### mutant-tests' "$r"
printf '%s\n' 'PASS: failed rebuild never runs an old executable'

make_mutant timeout 3
run timeout timeout --test-timeout 1
grep -q 'Outcome: timed-out' "$(report timeout)"
test ! -d "$(dirname "$(report timeout)")/work"
printf '%s\n' 'PASS: timeout and discard'

make_mutant unexplained 4
expect_infra run unexplained unexplained
grep -q 'Outcome: infrastructure-error' "$(report unexplained)"
printf '%s\n' 'PASS: unexplained nonzero is not detection'

make_mutant survived 5
# A dirty normal checkout is deliberately ignored, never cleaned or patched.
printf '%s\n' '#define VALUE 9' > "$repo/value.h"
printf '%s\n' 'keep me' > "$repo/untracked.txt"
git -C "$repo" diff --no-ext-diff > "$scratch/before.diff"
run survived survived
grep -q 'Outcome: survived' "$(report survived)"
git -C "$repo" diff --no-ext-diff > "$scratch/after.diff"
cmp "$scratch/before.diff" "$scratch/after.diff"
test -f "$repo/untracked.txt"
printf '%s\n' 'PASS: survivor and dirty user checkout preservation'

expect_infra run detected wrong-command --test-arg --bad-command
r=$(report wrong-command)
grep -q 'Original: infrastructure-error' "$r"
! grep -q '### apply-mutant' "$r"
expect_infra run detected not-a-test --test-arg --help
grep -q 'Original: infrastructure-error' "$(report not-a-test)"
printf '%s\n' 'PASS: invalid command and zero-exit help cannot pass the baseline'

expect_infra "$exe" run detected --repo "$repo" --mutants "$collection" --output "$scratch/slow-build" --cmake-arg -DSLOW_BUILD=ON --build-timeout 1
r=$(report slow-build)
grep -q 'Original: timed-out' "$r"
! grep -q '### original-tests' "$r"
! grep -q '### apply-mutant' "$r"
test ! -d "$(dirname "$r")/work"
printf '%s\n' 'PASS: native build timeout stops before tests and mutation'

# Separate improved test detects the intentional fixture survivor.
printf '%s\n' 'diff --git a/tests.c b/tests.c' '--- a/tests.c' '+++ b/tests.c' '@@ -17,7 +17,7 @@' '     }' '     if (VALUE == 3) { for (;;) sleep(1); }' '     if (VALUE == 4) { fprintf(stderr, "unexplained failure\n"); return 7; }' '-    if (VALUE != 1 && VALUE != 5) {' '+    if (VALUE != 1) {' '         fprintf(stderr, "tests.c:23: test condition failed: VALUE == 1\n");' '         abort();' '     }' > "$scratch/improved.patch"
run survived improved --test-patch "$scratch/improved.patch"
r=$(report improved)
grep -q 'Original: passed' "$r"
grep -q 'Outcome: detected' "$r"
# Replay must use archived patches, not these edited/deleted input files.
rm "$scratch/improved.patch"
printf '%s\n' 'invalid input now' > "$collection/survived/change.patch"
"$exe" reproduce "$(dirname "$r")" --output "$scratch/improved-replay"
grep -q 'Outcome: detected' "$(report improved-replay)"
printf '%s\n' 'PASS: improved test passes original, detects mutant; saved inputs replay'

# Unappliable edits are infrastructure, not detection.
expect_infra run survived bad-patch
grep -q 'Outcome: infrastructure-error' "$(report bad-patch)"
! grep -q '### mutant-build' "$(report bad-patch)"
printf '%s\n' 'PASS: rejected patch is not detection'

# A small collection: no accumulated changes, new baseline for each mutant.
rm -rf "$collection/survived" "$collection/timeout" "$collection/unexplained"
"$exe" run-all --repo "$repo" --mutants "$collection" --output "$scratch/all" --tests tests
test "$(printf '%s\n' "$scratch/all/"*/report.md | wc -l | tr -d ' ')" = 2
grep -q 'Outcome: detected' "$scratch/all/"detected-*/report.md
grep -q 'Outcome: build-failed' "$scratch/all/"build-failed-*/report.md
printf '%s\n' 'PASS: sequential collection and isolated baselines'

# Input errors must be clear and nonzero.
expect_infra "$exe" run ../escape --repo "$repo"
expect_infra "$exe" run detected --repo "$repo" --tests typo
expect_infra "$exe" run detected --repo "$repo" --test-timeout 0
expect_infra "$exe" run detected --repo "$repo" --typo value
printf '%s\n' 'PASS: CLI validation'
