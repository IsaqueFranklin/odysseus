package main

import "core:mem"
import "core:os"
import "core:testing"

@(test)
classification_is_conservative :: proc(t: ^testing.T) {
    ok := Command_Result{started=true}
    failed := Command_Result{started=true, exit_code=1}
    testing.expect_value(t, classify_test(ok, "no problems found\n"), "passed")
    testing.expect_value(t, classify_test(ok, "Total execution time: 0.1 seconds\nTest pubkey_sort PASSED (0.1 sec)"), "passed")
    testing.expect_value(t, classify_test(ok, "help text"), "infrastructure-error")
    testing.expect_value(t, classify_test(ok, "Total execution time: 0.1 seconds"), "infrastructure-error")
    testing.expect_value(t, classify_test(ok, "Unknown argument\nno problems found"), "infrastructure-error")
    testing.expect_value(t, classify_test(failed, "tests.c:10: test condition failed: value == 1"), "detected")
    testing.expect_value(t, classify_test(failed, "unexplained error"), "infrastructure-error")
    testing.expect_value(t, classify_test(Command_Result{started=true, exit_code=139, signal=11}, ""), "infrastructure-error")
    testing.expect_value(t, classify_test(Command_Result{started=true, timed_out=true}, "test condition failed: value"), "timed-out")
    testing.expect_value(t, classify_test(Command_Result{error="exec failed"}, ""), "infrastructure-error")
}

@(test)
input_validation :: proc(t: ^testing.T) {
    arena: mem.Dynamic_Arena
    mem.dynamic_arena_init(&arena)
    defer mem.dynamic_arena_destroy(&arena)
    context.allocator = mem.dynamic_arena_allocator(&arena)
    testing.expect_value(t, quote("plain"), "'plain'")
    testing.expect_value(t, quote("a'b"), "'a'\"'\"'b'")
    testing.expect(t, valid_id("cmp-equal") && valid_id("--flag") && !valid_id("../escape"))
    // Leading hyphens are harmless: IDs are used only as path components.
    testing.expect(t, !valid_id("") && !valid_id("Upper") && !valid_id("a/b"))
    testing.expect(t, valid_commit("1a53f4961f337b4d166c25fce72ef0dc88806618"))
    testing.expect(t, !valid_commit("HEAD") && !valid_commit("zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz"))
    defaults, defaults_err := parse_options([]string{})
    testing.expect(t, defaults_err == "" && defaults.revision == "master")
    c, err := parse_options([]string{"--test-arg", "--target=pubkey_sort", "--tests", "tests"})
    testing.expect(t, err == "" && c.tests == "tests" && len(c.test_args) == 1 && c.test_args[0] == "--target=pubkey_sort")
    _, problem := parse_options([]string{"--build-timeout", "zero"})
    testing.expect(t, problem != "")
}

@(test)
step_owns_command_snapshot :: proc(t: ^testing.T) {
    arena: mem.Dynamic_Arena
    mem.dynamic_arena_init(&arena)
    defer mem.dynamic_arena_destroy(&arena)
    context.allocator = mem.dynamic_arena_allocator(&arena)
    dir, err := os.make_directory_temp("", "odysseus-snapshot-*", context.allocator)
    testing.expect(t, err == nil)
    defer os.remove_all(dir)
    e := Experiment{directory=dir}
    args := []string{"/usr/bin/printf", "original"}
    r, _ := step(&e, "snapshot", dir, args, 2)
    testing.expect(t, command_ok(r))
    args[1] = "overwritten"
    testing.expect_value(t, e.steps[0].command[1], "original")
}
