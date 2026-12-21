package main

import "core:encoding/json"
import "core:fmt"
import "core:os"

collection_ids :: proc(dir: string) -> ([]string, string) {
    entries, err := os.read_all_directory_by_path(dir, context.allocator)
    if err != nil { 
      return nil, 
      fmt.aprintf("cannot list collection %s: %v", dir, err) 
    }

    ids := make([dynamic]string)
    for entry in entries {
        if entry.type != .Directory { continue }
        if !valid_id(entry.name) { 
          return nil, 
          fmt.aprintf("invalid mutant directory name: %s", entry.name) 
        }
        _, problem := load_metadata(join(dir, entry.name))
        if problem != "" { 
          return nil, 
          fmt.aprintf("%s: %s", entry.name, problem) 
        }

        if !os.exists(join(join(dir, entry.name), "change.patch")) { 
          return nil, 
          fmt.aprintf("%s: missing change.patch", entry.name) 
        }
        append(&ids, entry.name)
    }

    // A tiny insertion sort keeps campaigns deterministic without another API.
    for i := 1; i < len(ids); i += 1 {
        for j := i; j > 0 && ids[j] < ids[j-1]; j -= 1 { ids[j], ids[j-1] = ids[j-1], ids[j] }
    }
    if len(ids) == 0 { 
      return nil, 
      "no mutants found" 
    }
    return ids[:], ""
}

reproduce :: proc(directory: string, overrides: []string) -> int {
    dir := absolute(directory)
    text, err := read_text(join(dir, "result.json"))
    if err != "" { 
      fmt.eprintln(err); 
      return 2 
    }

    old: Experiment
    if e := json.unmarshal(transmute([]byte)text, &old); e != nil { 
      fmt.eprintln("invalid result.json:", e); 
      return 2 
    }

    if old.schema != 1 || !valid_id(old.id) || !valid_commit(old.commit) { 
      fmt.eprintln("result has no valid pinned commit, id, or supported schema"); 
      return 2 
    }

    c := old.config
    c.revision = old.commit
    c.test_patch = ""
    if old.config.test_patch != "" { 
      c.test_patch = join(dir, 
      "test-improvement.patch") 
    }

    if len(overrides) % 2 != 0 { 
      fmt.eprintln("reproduce overrides need values"); 
      return 2 
    }

    for i := 0; i < len(overrides); i += 2 {
        switch overrides[i] {
        case "--repo": c.repo = absolute(overrides[i+1])
        case "--output": c.output = absolute(overrides[i+1])
        case: fmt.eprintln("reproduce supports only --repo and --output overrides"); return 2
        }
    }

    if c.tests != "tests" && c.tests != "noverify_tests" && c.tests != "both" ||
       c.setup_timeout <= 0 || c.build_timeout <= 0 || c.test_timeout <= 0 ||
       c.setup_timeout > 86400 || c.build_timeout > 86400 || c.test_timeout > 86400 || c.repo == "" || c.output == "" {
        fmt.eprintln("invalid saved configuration"); return 2
    }
    return run_single(c, old.id, dir)
}

valid_commit :: proc(commit: string) -> bool {
    if len(commit) != 40 && len(commit) != 64 { return false }
    for ch in commit { if !(ch >= '0' && ch <= '9' || ch >= 'a' && ch <= 'f') { return false } }
    return true
}
