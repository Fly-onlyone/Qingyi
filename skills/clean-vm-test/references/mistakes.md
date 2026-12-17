# Mistakes that cost hours

What went wrong in earlier guest tests: the mistake, what happens then, and what to do instead.
Read it before writing or changing a test script, and before a pass meant to make the run
faster. The helpers named here are those of `scripts/Vm.ps1`.

A new mistake gets its row here, and its rule in the part of `SKILL.md` where a run needs it.

## Running things in the guest

| Mistake | What happens | Do instead |
|---|---|---|
| Starting a window program in the PowerShell Direct session | it runs in session 0; nothing appears on the desktop | `Start-GuestExe` |
| Looking for windows from that session | every `MainWindowHandle` is 0 | `Invoke-GuestScript` without `-Background` |
| Sending keys right after `Start-GuestExe` | the window has no focus; the keys open things on the desktop | `Show-GuestWindow` first |
| Running the guest code with `-ExecutionPolicy Bypass` and starting scripts from it | the bypass travels to child processes; a blocked install passes | `Invoke-GuestScript` clears it; keep it that way |

## Measuring and typing

| Mistake | What happens | Do instead |
|---|---|---|
| Measuring processor use inside a busy guest | the command never answers | `Get-GuestProcessorLoad` on the host |
| Measuring right after boot or install | Windows itself is busy; the baseline is useless | `Wait-GuestIdle` |
| Typing a whole string at once | the guest loses characters | `Send-Text` (one character per 60 ms) |

## Setting up the guest

| Mistake | What happens | Do instead |
|---|---|---|
| Naming a helper `Start-Vm` or `Stop-Vm` | it replaces the cmdlet and calls itself | the `-Guest` names |
| Setting the guest's memory before `Restore-Guest` | the restore puts the checkpoint's values back, and the guest starts with those | `Start-Guest -MemoryMb`, after the restore |
| Attaching a second DVD with the answer file | the ISO's own `autounattend.xml` can win | `provision.ps1` rebuilds the ISO |
| Copying files with `Copy-Item -ToSession` from a cloud-synced folder | "Cannot convert value 524320 to FileAttributes" | `Copy-ToGuest` (sends a zip) |

## Verdicts

| Mistake | What happens | Do instead |
|---|---|---|
| Marking a page case passed because the window exists | a blank page passes | read the screenshot |
| Trusting a click position after the layout changed | the click lands elsewhere | take a screenshot, read the position again |

## Speed

| Mistake | What happens | Do instead |
|---|---|---|
| A fixed wait after every action | most of it is idle; one project lost 42 of 100 minutes to sleeps, while pages drew in under a second | `Wait-Until` with the old time as the deadline |
| A new scheduled task per guest command | 3 to 4 s each before the command runs; about 500 commands is 20 to 30 minutes | the one guest helper |
| Fixing up the checkpoint at the start of every run | the same 3 to 8 minutes of setup, every pass | retake the checkpoint once; keep the old one under a dated name |
| Cutting the still stretches out of the film | a real hang disappears and the seek buttons point at the wrong time | keep the film real-time and uncut |
| Logging no durations | slow spots are found only by watching the film | `logs\timing.jsonl`, `Write-TimingSummary`, durations in the report |
| Removing a pause because it looks like a sleep | a dead button or a late redraw goes unseen | a `Hold-For` with a reason stays; a speed pass touches bare sleeps only |
| Proving a rig change with a full pass | an hour per try | `-Only` on a few cases, then one full pass |

## What the cases cover

| Mistake | What happens | Do instead |
|---|---|---|
| Test data that is small and tidy | a bug with CRLF files shipped twice; the guest's sample was nearly all LF | messy data as a fixture: line endings, names, size, files gone |
| Every picture at the default window size | a toolbar past the window's edge, found after the release | the window-state cases; `Set-GuestWindowSize` |
| A fix proven by a case that passes on both versions | a fix shipped half done; its case read a summary line | see the case fail on the previous package |
