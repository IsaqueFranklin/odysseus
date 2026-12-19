# Adding mutants

Mutants live as subdirectories under `mutants/` and require no changes to the Odin source. Each immediate directory represents one mutant ID and must contain two files:

```text
mutants/<id>/
  mutant.json
  change.patch
```

IDs may contain lowercase ASCII letters, digits, `-`, and `_` (no leading `.` or path separators). Non-directory files at the collection root are ignored, while any malformed mutant directory stops discovery with an error so broken entries are not silently skipped.

## Metadata format

`mutant.json` requires three nonempty string fields and supports one optional field:

```json
{
  "title": "Return failure after sorting public keys",
  "location": "src/secp256k1.c:350 — secp256k1_ec_pubkey_sort",
  "explanation": "Change the final success return from 1 to 0 while leaving sorting and argument checks unchanged.",
  "based_on": "libsecp256k1 v0.7.1"
}
```

- `title` (required) — short summary shown in `list` and `report.md`
- `location` (required) — file, line, and function targeted by the patch
- `explanation` (required) — concise description of the injected fault
- `based_on` (optional) — reference version or commit the patch was generated against

## Quick example

To test the layout by copying an existing mutant:

```sh
mkdir -p mutants/my-sort-return-zero
cp mutants/sort-return-zero/change.patch mutants/my-sort-return-zero/change.patch
cat > mutants/my-sort-return-zero/mutant.json <<'JSON'
{
  "title": "Return failure after sorting public keys",
  "location": "src/secp256k1.c:350 — secp256k1_ec_pubkey_sort",
  "explanation": "Change the final success return from 1 to 0 while leaving sorting and argument checks unchanged.",
  "based_on": "libsecp256k1 v0.7.1"
}
JSON

./build/odysseus list
./build/odysseus run my-sort-return-zero --repo _deps/secp256k1 --revision v0.7.1
```

Remove temporary directories from `mutants/` afterward so `run-all` does not include them.

## Creating a new patch

`change.patch` is a standard unified diff applied with `git apply`:

```diff
--- a/src/secp256k1.c
+++ b/src/secp256k1.c
@@ -347,7 +347,7 @@
     #pragma warning(pop)
     #endif
 
-    return 1;
+    return 0;
 }
 
 static void secp256k1_ecdsa_signature_load(const secp256k1_context* ctx, secp256k1_scalar* r, secp256k1_scalar* s, const secp256k1_ecdsa_signature* sig) {
```

Recommended workflow:

1. Create a throwaway clone of libsecp256k1 at the target revision.
2. Edit a single production location representing one specific API or behavioral fault.
3. Export the diff with `git diff -- src/... > mutants/<id>/change.patch`.
4. Review the diff to make sure it touches only production code—do not alter CMake configuration, test files, or assertions inside `change.patch`. Odysseus applies the patch verbatim and does not enforce this boundary automatically.
5. Run the mutant on its own and inspect the logs before running the full collection.

A patch that fails to compile produces `build-failed`. A patch that does not match the source context fails `git apply --check` and produces `infrastructure-error`.

When writing a test improvement to catch a surviving mutant, keep it in a separate patch file and pass it with `--test-patch`. See [writing regression tests](contributing-tests.md).
