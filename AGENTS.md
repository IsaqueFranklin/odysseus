# AGENTS.md

Odysseus is a patch-based mutation testing harness for `libsecp256k1`, written
in Odin.

## Build and test

```sh
cmake -S . -B build
cmake --build build
ctest --test-dir build --output-on-failure
```

## Working rules

- Never edit `_deps/secp256k1` (or any `--repo` checkout) directly; Odysseus
  only reads committed Git state. Generate mutant patches from a throwaway
  clone.
- Keep `mutants/` for curated mutants. Use `--mutants <dir>` for temporary or
  exploratory mutation runs.
- Keep `change.patch` scoped strictly to production code (no test files or
  build-system edits).

## Skills

- For creating `libsecp256k1` mutants, running Odysseus experiments, and
  triaging surviving mutants, read and follow
  [`.agents/skills/odysseus-mutate/SKILL.md`](.agents/skills/odysseus-mutate/SKILL.md).
