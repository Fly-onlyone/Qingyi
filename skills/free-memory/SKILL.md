---
name: free-memory
description: This skill should be used when a command, build, test, virtual machine or background task fails, is killed or is stopped for lack of memory, before asking the user anything about it and before retrying blindly. Typical signs are "out of memory", "not enough memory", "Insufficient system resources", "Unable to allocate ... MB of RAM", 0x800705AA, "The paging file is too small" (os error 1455), 0xC000012D, 0xC0000017, "LNK1102", "C1060", "memory allocation of N bytes failed", "std::bad_alloc", "Cannot allocate memory", "MemoryError", "JavaScript heap out of memory", "java.lang.OutOfMemoryError", "Killed" with exit code 137, and Claude Code's notice that a background command was "stopped because the system is running low on memory". Also when the user asks to "free up memory", "make room for the VM" or says "the machine is out of RAM". Gives the order of what to try without the user; asking them to close a program is the last step. Its script is for Windows.
---

# Free Memory

A job that ran short of memory is the session's to solve. The user is often away, and "please close some programs" costs them the work they have open. It is the last step here, never the first, also when the user is at the keyboard. Never close a program the session did not start.

The script lives in this skill's base directory (shown when the skill loads), called `<skill>` below. It needs PowerShell 7 and Windows; on another system, follow the steps with that system's own tools and skip step 4.

## 1. Find which limit was hit

```
pwsh <skill>/scripts/memory.ps1
```

It prints the available memory, the commit against its limit, and who holds the most. Each limit has its own cure:

| Sign | The limit | What helps |
|---|---|---|
| "available" is low; a guest does not start (0x800705AA); Claude Code stopped a background command for low memory; every program is slow | the machine's memory | steps 2 to 5 |
| "commit" is near its limit; "The paging file is too small" (os error 1455), 0xC000012D; a program fails to allocate while memory is available | memory plus page file | steps 2, 3 and 5. A trim does not help. Do not change the page file |
| one job dies while the machine has room: "JavaScript heap out of memory", `java.lang.OutOfMemoryError`, "CUDA out of memory", a job inside a container or WSL | a limit of its own: the runtime's heap (Node `--max-old-space-size`, the JVM's `-Xmx`), the graphics card's memory, the container's memory | that limit's own setting, or less data at once (step 2). The other programs have nothing to do with it; skip steps 3 to 6 |

## 2. Make the job smaller

- One heavy job at a time. Lower the tool's parallelism (cargo: `CARGO_BUILD_JOBS=2`). Most build tools and test runners have a setting for jobs or workers: read the tool's help for it, do not guess the flag.
- Fewer subagents that build or test at the same time.
- A guest: `Start-Guest -MinMemoryMb` of `qingyi:clean-vm-test` starts a smaller one by itself.
- Large data: in pieces.

## 3. Give up what the session itself holds

End what this session started and no longer needs, by its process or task id:

- builds that are done or idle, build servers, dev servers, watchers;
- an app, a browser or a guest it opened;
- background commands whose result is no longer waited for.

Another session's processes are not this session's. Leave them, and wait (step 5).

## 4. Trim working sets (Windows)

```
pwsh <skill>/scripts/memory.ps1 -Need <MB the job needs>
```

- Exit 0: the memory is there. Start the job at once; the gain is gone within minutes.
- Exit 2: it is not. The output says how much is missing and who holds the memory.

A trim takes pages out of the running programs' working sets. Windows keeps them and hands them back when a program touches them: nothing is closed, nothing is lost, and a trimmed program is slow for a moment when it is used again. The script spares the program whose window is in front unless the rest was not enough. Trim once, right before the memory is needed. Never in a loop.

## 5. Wait and try again

- A build of another session, or a guest, gives its memory back by itself. Go on with the part of the task that needs little memory, and try again every few minutes (steps 3 and 4 first, each time).
- Start what was stopped again at once, smaller (step 2). That is not a question for the user.
- Claude Code stops background commands when memory is critically low. Run the next try in the foreground, or wait for it with foreground calls of a few minutes each: a background waiter can be stopped too, and then nothing wakes the session.

The wait ends when the job runs, or when every other part of the task is done and 30 more minutes of tries brought nothing. Only then comes step 6.

## 6. Ask the user, last

One message with:

- what needs how much, and what is available;
- what was tried, and for how long;
- the largest holders by name and size, from the script, and which of them would give enough.

Then wait. Close a program of theirs only when they name it and say so.

## Never

- Close or end a program, a WSL distribution, a container or a guest that this session did not start, unless the user names it and says so. A trim is the only thing done to their programs.
- Shut down, restart or log off to get memory back.
- Change the page file, a Windows setting or another program's limits, or suspend another program.
- Purge the standby list: standby memory already counts as available.

## Additional Resources

- **`scripts/memory.ps1`**: the numbers, and `-Need <MB>`. It uses the functions in `../clean-vm-test/scripts/Vm.ps1`.
- **`../clean-vm-test/references/hyperv-notes.md`**, section "Memory": what was measured on one host (how a guest's start fails, that standby counts, what a trim gives and how long it lasts) and the steps `Start-Guest` takes by itself.
