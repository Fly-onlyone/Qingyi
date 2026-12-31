# Put the computer to sleep or into hibernation when this Claude Code session
# stops working, whatever made it stop: the work is done, the usage limit was
# reached, the session crashed or was closed. For "sleep when you finish or run
# out of usage", where the session may not be there any more to do it itself.
#
#   pwsh -NoProfile -File <skill>/scripts/watchdog.ps1 -Start -Action Sleep
#   pwsh -NoProfile -File <skill>/scripts/watchdog.ps1 -Start -Action Sleep -NotBefore 22:00
#   pwsh -NoProfile -File <skill>/scripts/watchdog.ps1 -PauseUntil 03:05
#   pwsh -NoProfile -File <skill>/scripts/watchdog.ps1 -Status
#   pwsh -NoProfile -File <skill>/scripts/watchdog.ps1 -Stop
#
# -Start leaves a hidden process behind that looks at the session's record in
# <config>/sessions every 20 seconds. Once the session has stopped for
# -IdleMinutes in a row, or is no longer running, it calls power.ps1, which
# warns on the screen and waits -DelaySeconds before it acts. Other sessions
# are not waited for, unless -WaitForOthers says so: sleep and hibernation only
# pause them.
#
# A session that pauses and goes on by itself has not stopped. The script sees it
# when Claude Code waits for a usage limit to reset; a session that set a timer
# of its own says so with -PauseUntil. Then no watchdog acts until that time,
# whichever session it watches.
#
# It cannot tell "finished" from "stopped to ask a question": both are a
# session that has stopped. One watchdog at a time, shared with the shutdown
# skill's watchdog: both use the same state file, so -Status and -Stop here see
# a shutdown watchdog too, and -Start replaces one. Windows only.
param(
    [switch]$Start,
    [switch]$Stop,
    [switch]$Status,
    # This session ends its turn now and goes on by a timer at this time: "HH:mm",
    # the next time the clock shows it, or "yyyy-MM-dd HH:mm". Needs no watchdog.
    [string]$PauseUntil,
    # Take that back: the session went on early, or will not go on.
    [switch]$EndPause,
    # Internal: the watching loop itself. -Start runs it in a process of its own.
    [switch]$Run,
    [ValidateSet("Sleep", "Hibernate")][string]$Action,
    # Wait until no other Claude Code session works. For a session that watches
    # other sessions: it is idle between their notices while they still work.
    [switch]$WaitForOthers,
    # The session to watch. Default: the one that calls this script.
    [string]$SessionId = $env:CLAUDE_CODE_SESSION_ID,
    # How long the session must have stopped. A turn that runs and a background
    # command that runs both count as work, so the default covers them: do not
    # raise it for a long build.
    [ValidateRange(1, 240)][int]$IdleMinutes = 10,
    # Do nothing before this time, whatever happens to the session. Written like
    # -PauseUntil, at most a week ahead.
    [string]$NotBefore,
    # With -Start: the user took back the time of the watchdog that runs. Without it
    # a start that names no time does not replace one that has a time.
    [switch]$DropTime,
    # Internal: -NotBefore for -Run, in a form that no culture or clock change bends.
    [long]$NotBeforeUnix,
    # How long after the session stopped the watchdog keeps waiting for what
    # holds the action back (a background command, a guest, another session).
    # The clock stands still before -NotBefore and while a session pauses.
    # Then it ends without acting, and the machine follows its own power plan.
    [ValidateRange(2, 1440)][int]$GiveUpMinutes = 240,
    [ValidateRange(30, 540)][int]$DelaySeconds = 120,
    [ValidateLength(1, 120)][string]$Reason = "The Claude Code session stopped working.",
    # Pass -DryRun on to power.ps1: everything runs, nothing happens to the machine.
    [switch]$DryRun,
    # Internal, for tests: a pause between two looks that is longer than this
    # means the machine was asleep.
    [ValidateRange(1, 3600)][int]$GapSeconds = 120,
    # Internal, for tests: how long after -PauseUntil the session may still come
    # back before it counts as stopped.
    [ValidateRange(1, 60)][int]$PauseMarginMinutes = 10
)
$ErrorActionPreference = "Stop"

if (($Start -or $Run) -and -not $Action) { throw "-Action is required: Sleep or Hibernate" }
$actionName = $Action
# What goes on unchanged to the loop's process and to power.ps1.
$passOn = @(if ($Action) { "-Action", $Action }; if ($WaitForOthers) { "-WaitForOthers" })
# Whether other sessions that work hold the action back.
$others = $WaitForOthers
$self = $PSCommandPath
$power = Join-Path $PSScriptRoot "power.ps1"
. "$PSScriptRoot/../../shutdown/scripts/watchdog-body.ps1"
