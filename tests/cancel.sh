#!/bin/sh
set -eu
exe=$1
project=$2
signal=${3:-TERM}
phase=${4:-original}
original_value=3
mutant_value=2
if [ "$phase" = mutant ]; then original_value=1; mutant_value=3; fi
scratch=$(mktemp -d "${TMPDIR:-/tmp}/odysseus-cancel.XXXXXX")
pid=
trap 'if [ -n "$pid" ]; then kill -TERM "$pid" 2>/dev/null || :; fi; rm -rf "$scratch"' EXIT HUP INT TERM
mkdir -p "$scratch/repo" "$scratch/mutants/cancel"
cp "$project/tests/fixture/"* "$scratch/repo/"
printf '%s\n' "#define VALUE $original_value" > "$scratch/repo/value.h"
git -C "$scratch/repo" init -q -b master
git -C "$scratch/repo" add .
git -C "$scratch/repo" -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm timeout
printf '%s\n' '{"title":"Cancellation fixture","location":"value.h","explanation":"Cancel a sleeping native workload."}' > "$scratch/mutants/cancel/mutant.json"
printf '%s\n' '--- a/value.h' '+++ b/value.h' '@@ -1 +1 @@' "-#define VALUE $original_value" "+#define VALUE $mutant_value" > "$scratch/mutants/cancel/change.patch"
"$exe" run cancel --repo "$scratch/repo" --mutants "$scratch/mutants" --output "$scratch/results" > "$scratch/terminal.log" 2>&1 &
pid=$!
ready=0
for ignored in $(seq 1 200); do
    for log in "$scratch/results/"*/*"$phase"-tests.log; do
        if [ -f "$log" ]; then ready=1; break; fi
    done
    if [ "$ready" = 1 ]; then break; fi
    sleep 0.05
done
test "$ready" = 1
kill -"$signal" "$pid"
if wait "$pid"; then exit 1; else test "$?" = 2; fi
pid=
for report in "$scratch/results/"*/report.md; do
    grep -q 'Outcome: infrastructure-error' "$report"
    grep -q 'interrupted' "$report"
    test ! -d "$(dirname "$report")/work"
    if [ "$phase" = original ]; then
        ! grep -q '### apply-mutant' "$report"
    else
        grep -q 'Original: passed' "$report"
    fi
done
printf 'PASS: SIG%s during %s stops workload, discards source, saves result\n' "$signal" "$phase"
