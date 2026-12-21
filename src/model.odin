package main

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

// These records are plain data, not objects with hidden lifecycle methods.
// Their field names also form the result.json format used by reproduce.
Metadata :: struct {
    title: string,
    location: string,
    explanation: string,
    based_on: string,
}
Config :: struct {
    repo: string, //this is the libsecp checkout
    revision: string, //this the exact commit
    mutants: string, //mutant collection
    output: string, //dir of the reports
    tests: string, //tests, noverify or both
    test_args: [dynamic]string, 
    cmake_args: [dynamic]string,
    test_patch: string,
    setup_timeout: int,
    build_timeout: int,
    test_timeout: int,
}
Step :: struct {
    name: string,
    command: []string,
    cwd: string,
    log: string,
    result: Command_Result,
}
Experiment :: struct {
    schema: int,
    id: string,
    metadata: Metadata,
    config: Config,
    commit: string,
    outcome: string,
    original: string,
    reason: string,
    cleanup: string,
    directory: string,
    steps: [dynamic]Step,
}

//Strings, JSON, arrays and reports use the current arena. No returned value
//escapes its command/experiment lifetime. OS handles are closed explicitly.
join :: proc(a, b: string) -> string { 
  return fmt.aprintf("%s/%s", a, b) 
}

absolute :: proc(p: string) -> string {
    //filepath.abs uses realpath on macOS and rejects not-yet-created paths.
    //Output directories need lexical absolutization, not existence checking.
    path := p
    if !filepath.is_abs(path) {
        cwd, err := os.get_working_directory(context.allocator)
        if err != nil { 
          return "" 
        }
        path = join(cwd, path)
    }
    result, err := filepath.clean(path)
    if err != nil { 
      return "" 
    }
    return result
}

read_text :: proc(path: string) -> (string, string) {
    data, err := os.read_entire_file(path, context.allocator)
    if err != nil { 
      return "", 
      fmt.aprintf("cannot read %s: %v", path, err) 
    }
    return string(data), ""
}

write_text :: proc(path, text: string) -> bool {
    //os.write_entire_file function does not accept a string, only bytes (slice), 
    //so we use transmute to tell the compiler to reinterpret the string as bytes in memory
    err := os.write_entire_file(path, transmute([]byte)text)
    if err != nil { 
      fmt.eprintfln("cannot write %s: %v", path, err); 
      return false 
    }
    return true
}

valid_id :: proc(id: string) -> bool {
    if len(id) == 0 || id[0] == '.' { 
      return false 
    }
    for ch in id {
        if !(ch >= 'a' && ch <= 'z' || ch >= '0' && ch <= '9' || ch == '-' || ch == '_') { 
          return false 
        }
    }
    return true
}

load_metadata :: proc(dir: string) -> (Metadata, string) {
    text, err := read_text(join(dir, "mutant.json"))
    if err != "" { 
      return {}, 
      err 
    }

    m: Metadata
    //transmute reinterprets the string as bytes without copying it, a direct memory reinterpretation
    //kinda like a casting to bytes
    //json.unmarshal function does not accept a string, only bytes (slice), 
    //so we use transmute to tell the compiler to reinterpret the string as bytes in memory
    if e := json.unmarshal(transmute([]byte)text, &m); e != nil { 
      return {}, 
      fmt.aprintf("invalid mutant.json: %v", e) 
    }

    if m.title == "" || m.location == "" || m.explanation == "" { 
      return {}, "metadata needs title, location and explanation" 
    }

    return m, ""
}

quote :: proc(s: string) -> string {
    escaped, _ := strings.replace_all(s, "'", "'\"'\"'")
    return fmt.aprintf("'%s'", escaped)
}

command_line :: proc(args: []string) -> string {
    b: strings.Builder
    for arg, i in args { if i > 0 { strings.write_string(&b, " ") }; strings.write_string(&b, quote(arg)) }
    return strings.to_string(b)
}

command_ok :: proc(r: Command_Result) -> bool {
    return r.started && !r.timed_out && r.error == "" && r.exit_code == 0 && r.signal == 0
}
