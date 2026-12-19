#+build linux, darwin
package main

import "core:c"
import "core:strings"
import "core:sync"
import "core:sys/posix"
import "core:time"

interrupted_signal: i32

// Lock-free integer store only: no allocation or I/O in the signal handler.
handle_interrupt :: proc "c" (signal: posix.Signal) {
    sync.atomic_store(&interrupted_signal, i32(signal))
}

was_interrupted :: proc() -> bool {
    return sync.atomic_load(&interrupted_signal) != 0
}

install_interrupt_handlers :: proc() -> bool {
    sync.atomic_store(&interrupted_signal, 0)
    if posix.signal(.SIGINT, handle_interrupt) == auto_cast posix.SIG_ERR {
        return false
    }
    if posix.signal(.SIGTERM, handle_interrupt) == auto_cast posix.SIG_ERR {
        return false
    }
    return true
}

Command_Result :: struct {
    started: bool,
    exit_code: int,
    signal: int,
    timed_out: bool,
    error: string,
}

// The only platform-facing interface. Inputs are borrowed for this call.
// Temporary C strings are explicitly freed. No shell is used.
// 125 is reserved for child setup/exec errors.
run_command :: proc(args: []string, cwd, log_path: string, timeout_seconds: int) -> (r: Command_Result) {
    if was_interrupted() {
        r.error = "interrupted"
        return
    }
    if len(args) == 0 || timeout_seconds <= 0 {
        r.error = "empty command or invalid timeout"
        return
    }

    // Prepare strings before fork. The extra zero-initialized slot terminates
    // execvp's argv. The outer defer frees strings only after the child is done.
    argv := make([]cstring, len(args) + 1)
    defer delete(argv)
    defer {
        for arg in argv {
            if arg != nil {
                delete(arg)
            }
        }
    }
    for arg, i in args {
        argv[i] = strings.clone_to_cstring(arg)
    }
    cdir := strings.clone_to_cstring(cwd)
    defer delete(cdir)
    clog := strings.clone_to_cstring(log_path)
    defer delete(clog)

    fd := posix.open(clog, {.WRONLY, .CREAT, .TRUNC}, {.IRUSR, .IWUSR})
    if fd == -1 {
        r.error = "cannot open command log"
        return
    }
    defer posix.close(fd)

    pid := posix.fork()
    if pid == -1 {
        r.error = "fork failed"
        return
    }
    if pid == 0 {
        // Child branch: establish its own process group, redirect the streams,
        // then replace this process with the requested executable.
        // After fork: POSIX calls only; no Odin allocation or normal exit().
        if posix.setsid() == -1 {
            posix._exit(125)
        }
        if posix.chdir(cdir) != .OK {
            posix._exit(125)
        }
        null := posix.open("/dev/null", {})
        if null == -1 {
            posix._exit(125)
        }
        if posix.dup2(null, 0) == -1 || posix.dup2(fd, 1) == -1 || posix.dup2(fd, 2) == -1 {
            posix._exit(125)
        }
        posix.close(null)
        posix.close(fd)
        posix.execvp(argv[0], raw_data(argv))
        // execvp returns only if it could not start the requested executable.
        posix._exit(125)
    }

    // Parent branch: observe exit without reaping yet. NOWAIT keeps the child's
    // PID reserved until we have stopped its remaining process-group members.
    r.started = true
    start := time.tick_now()
    for {
        if was_interrupted() {
            r.error = "interrupted"
            break
        }
        info: posix.siginfo_t
        if posix.waitid(.P_PID, posix.id_t(pid), &info, {.EXITED, .NOHANG, .NOWAIT}) != 0 {
            if posix.errno() == .EINTR {
                continue
            }
            r.error = "waitid failed"
            break
        }
        if info.si_pid != 0 {
            break
        }
        if time.tick_since(start) >= time.Duration(timeout_seconds) * time.Second {
            r.timed_out = true
            break
        }
        time.sleep(10 * time.Millisecond)
    }

    // Also stop leftover children on normal exit. Tools must not daemonize.
    // Kill the leader first on cancellation, so it cannot establish a new
    // session after a too-early group kill. It remains unreaped until below.
    if r.timed_out || r.error != "" {
        posix.kill(pid, posix.Signal(posix.SIGKILL))
    }
    posix.kill(-pid, posix.Signal(posix.SIGKILL))

    // Reap the leader exactly once and translate its status for the caller.
    // A signal may interrupt waitpid itself; EINTR means retry that wait.
    status: c.int
    for posix.waitpid(pid, &status, {}) == -1 {
        if posix.errno() != .EINTR {
            r.error = "waitpid failed"
            return
        }
    }
    if posix.WIFEXITED(status) {
        r.exit_code = int(posix.WEXITSTATUS(status))
    }
    if posix.WIFSIGNALED(status) {
        r.signal = int(posix.WTERMSIG(status))
        r.exit_code = 128 + r.signal
    }
    if r.exit_code == 125 {
        r.error = "child setup or exec failed (reserved exit 125)"
    }
    return
}
