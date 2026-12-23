package main

import "core:fmt"
import "core:os"
import "core:strings"

step :: proc(e: ^Experiment, name, cwd: string, args: []string, timeout: int) -> (Command_Result, string) {
    log := fmt.aprintf("%02d-%s.log", len(e.steps) + 1, name)
    result := run_command(args, cwd, join(e.directory, log), timeout)
    //The caller may pass a slice literal on its stack. Own the argv record
    //until reports are saved, string bytes already have command-arena lifetime.
    saved_args := make([]string, len(args))
    copy(saved_args, args)
    append(&e.steps, Step{name, saved_args, cwd, log, result})
    text, _ := read_text(join(e.directory, log))
    return result, text
}

//Only a recognized native assertion is detection. Other crashes/nonzero exits
//need investigation and are deliberately classified as infrastructure errors.
classify_test :: proc(r: Command_Result, output: string) -> string {
    if r.timed_out { 
      return "timed-out" 
    }

    if r.error != "" || !r.started { 
      return "infrastructure-error" 
    }

    if strings.contains(output, "Unknown argument") || strings.contains(output, "Error: target") { 
      return "infrastructure-error" 
    }

    if r.exit_code != 0 {
        if strings.contains(output, "test condition failed:") { 
          return "detected" 
        }
        return "infrastructure-error"
    }

    if strings.contains(output, "no problems found") { 
      return "passed" 
    }

    if strings.contains(output, "Total execution time:") && strings.contains(output, " PASSED (") { 
      return "passed" 
    }
    return "infrastructure-error"
}

targets :: proc(tests: string) -> []string {
    result := make([dynamic]string)
    if tests == "both" { 
      append(&result, "tests", "noverify_tests") 
    } else { 
      append(&result, tests) 
    }
    return result[:]
}

build_and_test :: proc(e: ^Experiment, source, build, phase: string) -> (string, string) {
    c := e.config
    configure := make([dynamic]string)

    //Modules are passed explicitly. Upstream leaves recovery OFF, and other
    //defaults can change between releases. Later --cmake-arg values override.
    //silentpayments is unused (a warning, not a configure failure) before it exists.
    append(&configure, "cmake", "-S", source, "-B", build, "-G", "Unix Makefiles",
        "-DCMAKE_BUILD_TYPE=RelWithDebInfo", "-DSECP256K1_BUILD_TESTS=ON",
        "-DSECP256K1_BUILD_BENCHMARK=OFF", "-DSECP256K1_BUILD_EXHAUSTIVE_TESTS=OFF",
        "-DSECP256K1_BUILD_CTIME_TESTS=OFF", "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
        "-DSECP256K1_ENABLE_MODULE_ECDH=ON",
        "-DSECP256K1_ENABLE_MODULE_RECOVERY=ON",
        "-DSECP256K1_ENABLE_MODULE_EXTRAKEYS=ON",
        "-DSECP256K1_ENABLE_MODULE_SCHNORRSIG=ON",
        "-DSECP256K1_ENABLE_MODULE_MUSIG=ON",
        "-DSECP256K1_ENABLE_MODULE_ELLSWIFT=ON",
        "-DSECP256K1_ENABLE_MODULE_SILENTPAYMENTS=ON")

    append(&configure, ..c.cmake_args[:])
    r, _ := step(e, fmt.aprintf("%s-configure", phase), source, configure[:], c.build_timeout)
    if !command_ok(r) {
        if r.timed_out { 
          return "timed-out", 
          "CMake configure timed out" 
        }
        return "infrastructure-error", "CMake configure failed; inspect its log"
    }

    build_args := make([dynamic]string)
    append(&build_args, "cmake", "--build", build, "--parallel", "1", "--target")
    append(&build_args, ..targets(c.tests))
    r, _ = step(e, fmt.aprintf("%s-build", phase), source, build_args[:], c.build_timeout)

    //A completely new build tree per phase is intentional: no stale binary,
    //dependency timestamp or incremental cache can turn a build failure green.
    if !command_ok(r) {
        if r.timed_out { 
          return "timed-out", 
          "native build timed out; tests were not run" 
        }
        if r.error != "" || r.signal != 0 { 
          return "infrastructure-error", "build tool could not run or crashed; tests were not run" 
        }
        return "build-failed", "native build failed; tests were not run"
    }

    for file in ([]string{"compile_commands.json", "CMakeCache.txt"}) {
        if data, err := read_text(join(build, file)); err == "" {
            if !write_text(join(e.directory, fmt.aprintf("%s-%s", phase, file)), data) { 
              return "infrastructure-error", "cannot save build evidence" 
            }
        }
    }

    overall := "passed"
    reason := "all selected native workloads completed successfully"
    for target in targets(c.tests) {
        executable := ""
        for candidate in ([]string{join(join(build, "bin"), target), join(join(build, "src"), target), join(build, target)}) {
            if os.exists(candidate) { 
              executable = candidate; 
              break 
            }
        }
        if executable == "" { 
          return "infrastructure-error", 
          fmt.aprintf("built target %s has no executable in a supported location", target) 
        }

        args := make([dynamic]string)
        append(&args, executable)
        append(&args, ..c.test_args[:])
        test_result, output := step(e, fmt.aprintf("%s-%s", phase, target), build, args[:], c.test_timeout)
        status := classify_test(test_result, output)

        // Run both requested executables even if the first detects the mutant.
        // Infrastructure/timeout takes precedence over a partial detection.
        if status == "infrastructure-error" || status == "timed-out" {
            overall = status
            reason = fmt.aprintf("%s: %s; %s; inspect its native output", target, status, test_result.error)
        } else if status == "detected" && overall == "passed" {
            overall = "detected"
            reason = fmt.aprintf("%s reported a native CHECK assertion failure", target)
        }
    }
    return overall, reason
}

//This is the experiment's control flow; the helpers above perform one phase.
//Start with a blocked outcome. Only a complete baseline -> mutant run replaces
//it with a valid mutation result. Early returns still execute workspace cleanup.
execute_experiment :: proc(e: ^Experiment) {
    e.outcome = "infrastructure-error"
    e.original = "not run"
    c := e.config

    //Own a private workspace. The durable report directory is its parent,
    //so cleanup removes source/build files but leaves logs and archived inputs.
    work := join(e.directory, "work")
    if os.make_directory(work) != nil {
        e.reason = "cannot create private workspace"
        return
    }
    defer {
        if err := os.remove_all(work); err != nil {
            e.cleanup = fmt.aprintf("FAILED: %v; remove %s manually", err, work)
            e.outcome = "infrastructure-error"
        } else {
            e.cleanup = "private source and both build trees discarded"
        }
    }

    //Pin committed input, then check it out in a separate repository.
    //c.repo is only read; every checkout/apply below operates on source.
    r, text := step(e, "resolve-revision", c.repo,
        []string{"git", "rev-parse", "--verify", "--end-of-options", fmt.aprintf("%s%s", c.revision, "^{commit}")}, c.setup_timeout)
    if !command_ok(r) {
        e.reason = "could not resolve the requested Git commit"
        return
    }
    e.commit = strings.trim_space(text)
    if len(e.commit) != 40 && len(e.commit) != 64 {
        e.reason = "unexpected Git object ID"
        return
    }
    source := join(work, "source")
    r, _ = step(e, "clone", work,
        []string{"git", "-c", "core.hooksPath=/dev/null", "clone", "--quiet", "--no-hardlinks", "--no-checkout", "--", c.repo, source}, c.setup_timeout)
    if !command_ok(r) {
        e.reason = "isolated Git clone failed"
        return
    }
    r, _ = step(e, "checkout", work,
        []string{"git", "-c", "core.hooksPath=/dev/null", "-C", source, "checkout", "--detach", e.commit}, c.setup_timeout)
    if !command_ok(r) {
        e.reason = "checkout of the pinned commit failed"
        return
    }

    //A test improvement belongs to BOTH versions. Apply it before testing
    //the original, the production mutation has not been applied at this point
    if c.test_patch != "" {
        r, _ = step(e, "apply-test-improvement", source, []string{"git", "apply", "--check", "--", join(e.directory, "test-improvement.patch")}, c.setup_timeout)
        if !command_ok(r) {
            e.reason = "test improvement does not apply cleanly"
            return
        }
        r, _ = step(e, "test-improvement", source, []string{"git", "apply", "--", join(e.directory, "test-improvement.patch")}, c.setup_timeout)
        if !command_ok(r) {
            e.reason = "cannot apply test improvement"
            return
        }
    }

    //Baseline gate: any original failure stops before mutation.
    status, reason := build_and_test(e, source, join(work, "baseline-build"), "original")
    if status != "passed" {
        e.original = status
        e.reason = fmt.aprintf("original did not pass: %s; mutant not applied", reason)
        return
    }
    e.original = "passed"

    //Apply exactly the archived implementation patch, without changing tests.
    r, _ = step(e, "check-mutant", source, []string{"git", "apply", "--check", "--", join(e.directory, "change.patch")}, c.setup_timeout)
    if !command_ok(r) {
        e.reason = "mutation patch does not apply cleanly to this revision (or conflicts with the test improvement)"
        return
    }

    r, _ = step(e, "apply-mutant", source, []string{"git", "apply", "--", join(e.directory, "change.patch")}, c.setup_timeout)
    if !command_ok(r) {
        e.reason = "mutation patch could not be applied"
        return
    }

    //Use the SAME configuration/argv but a NEW build tree. Passing the
    //changed implementation means survival only for this recorded workload.
    status, reason = build_and_test(e, source, join(work, "mutant-build"), "mutant")
    if status == "passed" {
        status = "survived"
    }
    e.outcome = status
    e.reason = reason
    //The workspace defer runs before run_single writes the final reports.
}
