package main

import "core:os"
import "core:fmt"
import "core:testing"
import "core:mem"
import "core:time"

@(test)
process_success :: proc(t: ^testing.T) {
    dir, err := os.make_directory_temp("", "odysseus-process-*", context.allocator)
    testing.expect(t, err == nil)
    defer delete(dir)
    defer os.remove_all(dir)
    log := fmt.aprintf("%s/success.log", dir)
    defer delete(log)
    r := run_command([]string{"/usr/bin/true"}, dir, log, 2)
    testing.expect(t, r.started && r.exit_code == 0 && !r.timed_out && r.error == "", "a successful child must be recognized")
}

@(test)
process_timeout_and_descendants :: proc(t: ^testing.T) {
    arena: mem.Dynamic_Arena
    mem.dynamic_arena_init(&arena)
    defer mem.dynamic_arena_destroy(&arena)
    context.allocator = mem.dynamic_arena_allocator(&arena)
    dir, err := os.make_directory_temp("", "odysseus-group-*", context.allocator)
    testing.expect(t, err == nil)
    defer os.remove_all(dir)
    marker := join(dir, "escaped-child")
    script := fmt.aprintf("(sleep 2; touch %s) & wait", quote(marker))
    r := run_command([]string{"/bin/sh", "-c", script}, dir, join(dir, "timeout.log"), 1)
    testing.expect(t, r.timed_out, fmt.aprintf("the command must time out: %v; script=%s", r, script))
    time.sleep(1500 * time.Millisecond)
    testing.expect(t, !os.exists(marker), "timeout must kill descendants, not just the shell")
    script = fmt.aprintf("(sleep 1; touch %s) & exit 0", quote(marker))
    r = run_command([]string{"/bin/sh", "-c", script}, dir, join(dir, "normal.log"), 3)
    testing.expect(t, command_ok(r))
    time.sleep(1200 * time.Millisecond)
    testing.expect(t, !os.exists(marker), "normal exit must also clean leftover descendants")
}

@(test)
process_failures_and_output :: proc(t: ^testing.T) {
    arena: mem.Dynamic_Arena
    mem.dynamic_arena_init(&arena)
    defer mem.dynamic_arena_destroy(&arena)
    context.allocator = mem.dynamic_arena_allocator(&arena)
    dir, err := os.make_directory_temp("", "odysseus-errors-*", context.allocator)
    testing.expect(t, err == nil)
    defer os.remove_all(dir)
    log := join(dir, "output.log")
    r := run_command([]string{"/bin/sh", "-c", "printf stdout; printf stderr >&2; exit 7"}, dir, log, 2)
    text, _ := read_text(log)
    testing.expect(t, r.exit_code == 7 && r.error == "" && text == "stdoutstderr")
    r = run_command([]string{"/definitely/not/an/executable"}, dir, log, 2)
    testing.expect(t, r.error != "" && r.exit_code == 125)
    r = run_command([]string{"/usr/bin/true"}, join(dir, "missing-cwd"), log, 2)
    testing.expect(t, r.error != "")
    r = run_command([]string{"/usr/bin/true"}, dir, join(dir, "missing/log"), 2)
    testing.expect(t, !r.started && r.error != "")
    r = run_command(nil, dir, log, 0)
    testing.expect(t, !r.started && r.error != "")
}
