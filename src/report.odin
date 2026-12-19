package main

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"

save_report :: proc(e: ^Experiment) -> bool {
    data, err := json.marshal(e^, {pretty=true, use_spaces=true, spaces=2})
    if err != nil { fmt.eprintfln("cannot serialize result: %v", err); return false }
    if !write_text(join(e.directory, "result.json"), string(data)) { return false }
    b: strings.Builder
    fmt.sbprintf(&b, "# %s\n\nOutcome: %s\n\nOriginal: %s\n\n", e.id, e.outcome, e.original)
    fmt.sbprintf(&b, "**%s**\n\nLocation: `%s`\n\n%s\n\n", e.metadata.title, e.metadata.location, e.metadata.explanation)
    fmt.sbprintf(&b, "## Interpretation\n\n%s\n\n", e.reason)
    strings.write_string(&b, "A survivor is only an observation about this build and workload. It is not proof of a bug or a missing test. A detected assertion is evidence of a behavioral difference, not a security claim. Build failures and timeouts are not detected mutants.\n\n")
    fmt.sbprintf(&b, "## Inputs\n\n- Repository: `%s`\n- Resolved commit: `%s`\n- Selected executables: `%s`\n- Native arguments: `%s`\n- Separate test improvement: `%v`\n- Timeouts (setup / build / test): %d / %d / %d seconds\n- Cleanup: %s\n\n", e.config.repo, e.commit, e.config.tests, command_line(e.config.test_args[:]), e.config.test_patch != "", e.config.setup_timeout, e.config.build_timeout, e.config.test_timeout, e.cleanup)
    patch, _ := read_text(join(e.directory, "change.patch"))
    fmt.sbprintf(&b, "## Concrete edit\n\n```diff\n%s```\n\n", patch)
    strings.write_string(&b, "## Commands and complete logs\n\nThe commands below show the historical private paths; those source/build trees have been discarded. Use reproduce to create new ones. stdout and stderr share each log.\n\n")
    for s in e.steps {
        fmt.sbprintf(&b, "### %s\n\n- Log: [%s](%s)\n- Exit: %d; signal: %d; timeout: %v; infrastructure error: `%s`\n\n```sh\ncd %s\n%s\n```\n\n", s.name, s.log, s.log, s.result.exit_code, s.result.signal, s.result.timed_out, s.result.error, quote(s.cwd), command_line(s.command))
        output, _ := read_text(join(e.directory, s.log))
        shown := 0
        for line in strings.split_lines(output) {
            if strings.contains(line, "test condition failed:") || strings.contains(line, "error:") || strings.contains(line, "Error:") || strings.contains(line, "Unknown argument") || strings.contains(line, "FAILED") {
                fmt.sbprintf(&b, "> %s\n\n", line[:min(len(line), 500)])
                shown += 1
                if shown == 3 { break }
            }
        }
    }
    exe, _ := os.get_executable_path(context.allocator)
    fmt.sbprintf(&b, "## Reproduce\n\n```sh\n%s reproduce %s\n```\n\nThis reuses the pinned commit, saved mutation and saved test patch, and the same test/build arguments. It needs the repository (override with `--repo PATH` if moved), Git, CMake, make and a C compiler. Toolchains and environment are not hermetically captured. Inspect `result.json`, `change.patch`, `mutant.json`, and the build evidence for all recorded inputs.\n", quote(exe), quote(e.directory))
    return write_text(join(e.directory, "report.md"), strings.to_string(b))
}

run_single :: proc(c: Config, id, input_dir: string) -> int {
    m, err := load_metadata(input_dir)
    if err != "" { fmt.eprintln(err); return 2 }
    patch, pe := read_text(join(input_dir, "change.patch"))
    if pe != "" || len(patch) == 0 { fmt.eprintln("missing or empty change.patch", pe); return 2 }
    metadata, _ := read_text(join(input_dir, "mutant.json"))
    test_patch := ""
    if c.test_patch != "" {
        test_patch, err = read_text(c.test_patch)
        if err != "" { fmt.eprintln(err); return 2 }
    }
    if e := os.make_directory_all(c.output); e != nil && e != .Exist { fmt.eprintfln("cannot create output directory %s: %v", c.output, e); return 2 }
    dir, de := os.make_directory_temp(c.output, fmt.aprintf("%s-*", id), context.allocator)
    if de != nil { fmt.eprintln("cannot create result directory:", de); return 2 }
    if !write_text(join(dir, "change.patch"), patch) || !write_text(join(dir, "mutant.json"), metadata) { return 2 }
    if c.test_patch != "" && !write_text(join(dir, "test-improvement.patch"), test_patch) { return 2 }
    e := Experiment{schema=1, id=id, metadata=m, config=c, directory=dir}
    execute_experiment(&e)
    if !save_report(&e) { return 2 }
    fmt.printfln("%-24s %-22s original=%s\n  %s\n  report: %s", id, e.outcome, e.original, e.reason, join(dir, "report.md"))
    if e.outcome == "infrastructure-error" { return 2 }
    return 0
}
