package main

import "core:fmt"
import "core:mem"
import "core:os"
import "core:strconv"

usage :: proc() {
    fmt.println(`odysseus — explicit libsecp256k1 mutation experiments

  odysseus list [--mutants DIR]
  odysseus run ID [options]
  odysseus run-all [options]
  odysseus inspect RESULT_DIRECTORY
  odysseus reproduce RESULT_DIRECTORY [--repo DIR] [--output DIR]

Options:
  --repo DIR              local Git repository (required for run/run-all)
  --revision REF          commit/tag to test; default master (committed files only)
  --mutants DIR           editable collection; default ./mutants
  --output DIR            reports and logs; default ./results
  --tests WHICH           tests, noverify_tests, or both (default both)
  --test-arg ARG          one native argument; repeat (replaces default arguments)
  --cmake-arg ARG         extra configure argument; repeat
  --test-patch FILE       separate test improvement, applied to BOTH versions
  --setup-timeout SEC     Git command limit (default 60)
  --build-timeout SEC     each configure/build limit (default 180)
  --test-timeout SEC      each test executable limit (default 30)

Default native arguments:
  --iterations=1 --seed=00000000000000000000000000000001 --log=1 --jobs=0
When using --test-arg, include your desired iterations, seed and --log=1.
Configure always enables the optional modules explicitly, including recovery
(upstream default OFF) and silentpayments. Bundled mutants still need
--revision v0.7.1; silentpayments is only a CMake warning on that release.
A completed experiment exits 0; invalid input/baseline/infrastructure exits 2.`)
}

parse_options :: proc(args: []string) -> (c: Config, error: string) {
    //here we are defaulting some variables inside the Config struct in model.odin
    c = Config{
      revision="master",
      mutants="mutants", 
      output="results", 
      tests="both", 
      setup_timeout=60, 
      build_timeout=180, 
      test_timeout=30
    }

    for i := 0; i < len(args); i += 2 {
        if i + 1 >= len(args) { 
          return c, fmt.aprintf("missing value for %s", args[i]) 
        }

        key, value := args[i], args[i+1]
        if value == "" { 
          return c, fmt.aprintf("empty value for %s", key) 
        }

        switch key {
        case "--repo": c.repo = value
        case "--revision": c.revision = value
        case "--mutants": c.mutants = value
        case "--output": c.output = value
        case "--tests": c.tests = value
        case "--test-arg": append(&c.test_args, value)
        case "--cmake-arg": append(&c.cmake_args, value)
        case "--test-patch": c.test_patch = value
        case "--setup-timeout", "--build-timeout", "--test-timeout":
            //Here we are converting the string into an integer and checking if it is succesful
            //instead of writing three different cases and duplicating code we do this
            n, ok := strconv.parse_int(value)
            if !ok || n <= 0 || n > 86400 { 
              return c, "timeouts must be integers from 1 to 86400 seconds" 
            }
            //Until here the treatment of the three options is exactly the same
            if key == "--setup-timeout" { c.setup_timeout = n }
            if key == "--build-timeout" { c.build_timeout = n }
            if key == "--test-timeout" { c.test_timeout = n }
        //For the last case below, when it does not have a key, Odin understands it as not being any of the other cases, this is the default
        case: return c, fmt.aprintf("unknown option: %s", key)
        }
    }

    if c.tests != "tests" && c.tests != "noverify_tests" && c.tests != "both" { 
      return c, "--tests must be tests, noverify_tests, or both" 
    }

    if len(c.test_args) == 0 { 
      append(&c.test_args, "--iterations=1", "--seed=00000000000000000000000000000001", "--log=1", "--jobs=0") 
    }

    if c.repo != "" {
      //this transforms relative paths into absolute paths on the system
      //this has the objective of not letting Odysseus look for files in the wrong directory 
      //using absolute paths helps with that
      c.repo = absolute(c.repo) 
    }

    //the same absolute paht for mutants and outputs is done here
    c.mutants = absolute(c.mutants)
    c.output = absolute(c.output)

    if c.test_patch != "" { 
      c.test_patch = absolute(c.test_patch) 
    }
    
    return c, ""
}

cli :: proc() -> int {
    //All command-lifetime strings/arrays are owned here. Process/file handles
    //have their own defers. This small sequential v1 keeps no persistent heap.
    arena: mem.Dynamic_Arena
    mem.dynamic_arena_init(&arena)
    defer mem.dynamic_arena_destroy(&arena)
    context.allocator = mem.dynamic_arena_allocator(&arena)

    //failure prevents the command from proceeding
    if !install_interrupt_handlers() { 
      fmt.eprintln("cannot install interrupt handlers"); 
      return 2 
    }

    a := os.args[1:]
    if len(a) == 0 || a[0] == "--help" || a[0] == "help" { 
      usage(); 
      return 0 
    }

    //this here is to print the reports (inspect them)
    if a[0] == "inspect" {
        if len(a) != 2 { 
          fmt.eprintln("inspect needs one result directory"); 
          return 2 
        }

        text, err := read_text(join(a[1], "report.md"))
        if err != "" { 
          fmt.eprintln(err); 
          return 2 
        }

        fmt.print(text)
        return 0
    }

    if a[0] == "reproduce" {
        if len(a) < 2 { 
          fmt.eprintln("reproduce needs a result directory"); 
          return 2 
        }

        return reproduce(a[1], a[2:])
    }

    start := 1
    if a[0] == "run" {
        if len(a) < 2 || !valid_id(a[1]) { 
          fmt.eprintln("run needs a lowercase mutant ID (letters, digits, - or _)"); 
          return 2 
        }
        start = 2
    } else if a[0] != "list" && a[0] != "run-all" { 
      fmt.eprintln("unknown command; use --help"); 
      return 2 
    }

    c, err := parse_options(a[start:])
    if err != "" { 
      fmt.eprintln(err); 
      return 2 
    }

    if a[0] != "list" && c.repo == "" { 
      fmt.eprintln("--repo is required"); 
      return 2 
    }

    if a[0] == "run" { 
      return run_single(c, a[1], join(c.mutants, a[1])) 
    }

    ids, problem := collection_ids(c.mutants)
    if problem != "" { 
      fmt.eprintln(problem); 
      return 2 
    }

    if a[0] == "list" {
        for id in ids {
            m, _ := load_metadata(join(c.mutants, id))
            fmt.printfln("%s — %s\n  %s\n  %s\n  patch: %s\n", id, m.title, m.location, m.explanation, join(join(c.mutants, id), "change.patch"))
        }
        fmt.printfln("%d mutants", len(ids))
        return 0
    }

    code := 0
    for id in ids {
        if was_interrupted() { 
          fmt.eprintln("campaign interrupted"); 
          return 2 
        }
        if run_single(c, id, join(c.mutants, id)) != 0 { 
          code = 2 
        }
    }

    fmt.printfln("Processed %d mutant IDs; reports under %s", len(ids), c.output)
    return code
}

main :: proc() {
    code := cli()
    if code != 0 { os.exit(code) }
}
