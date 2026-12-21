use std::os::unix::process::CommandExt;
use std::process::Command;

/// Child gets SIGTERM when the daemon dies for any reason (stdin EOF exit, SIGTERM, SIGKILL),
/// so long-running helpers like `pactl subscribe` are never orphaned.
pub fn die_with_parent(cmd: &mut Command) -> &mut Command {
    let parent = std::process::id() as libc::pid_t;
    // SAFETY: only async-signal-safe calls (prctl, getppid, _exit) between fork and exec.
    unsafe {
        cmd.pre_exec(move || {
            libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
            if libc::getppid() != parent {
                libc::_exit(1); // parent already gone before prctl took effect
            }
            Ok(())
        });
    }
    cmd
}
