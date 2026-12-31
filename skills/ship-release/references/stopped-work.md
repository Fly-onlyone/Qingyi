# Memory and Stopped Work

For any kind whose build, tests or guest are heavy on this machine. The run owns the machine's
memory and never stops to ask about it. The user is away and cannot answer.

- **Before a heavy build, read the free memory.** On a 16 GB host:
  - one heavy build at a time, with the build tool's parallelism lowered (cargo: `CARGO_BUILD_JOBS=2`);
  - at most two worktree agents building at once;
  - no build while a guest runs.
- **Long steps must survive Claude Code's low-memory reaper**, which stops background commands and
  agents. This covers a full test suite, a wiki or docs sync, the package build and a guest run.
  - Run them as foreground commands under the tool's time limit, or as a scheduled task of the
    current user (`Register-ScheduledTask`, then `Start-ScheduledTask`), detached, that writes to a log.
  - Wait for them in foreground chunks of under 5 minutes, reading the log. A background waiter is
    the first thing stopped when the host runs low beside a guest, and nothing then wakes the
    session.
- **When Claude Code stops a command or an agent for low memory, or a usage limit stops it:**
  - start it again at once, with less parallelism. This is not a question for the user;
  - reclaim memory and disk first: the build output (`target/`) of worktrees already merged, and
    this run's own idle helpers.
- **When a step keeps dying after two tries at lower parallelism**, run the work one step at a time.
  Close only the processes this run started.
- **When memory still runs short** (a build keeps dying, the guest does not start although
  `Start-Guest` trimmed, tried a smaller guest and waited), load `qingyi:free-memory` and follow its
  order. Asking the user to close a program is its last step, when nothing else of the release can
  move.
- **A bug that shows up along the way** (a flaky test, a tool that breaks) is fixed in the run, as
  "Nothing found is shipped open" in `SKILL.md` says. It is not handed to the user.

## What went wrong before

- A 16 GB host ran out of memory with a 4096 MB guest beside the builds, and Claude Code stopped the guest run; a smaller guest held. Never build a release while the guest runs. A run stopped for memory is started again at once.
- A background command that waited for the guest run was stopped by Claude Code for low memory, and nothing was left to wake the session. Wait in the foreground.
- A release run stopped twice to ask whether to restart a build that Claude Code had stopped for low memory. The owner was away, and the answer is always yes: restart with less parallelism.
- Two sessions that build share the build tool's lock on its output folder (cargo's on `target/`); a check that seems to hang is waiting for the other.
