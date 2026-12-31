# Shut the computer down, because the user asked for that:
#   pwsh -NoProfile -File <skill>/scripts/power.ps1
#   pwsh -NoProfile -File <skill>/scripts/power.ps1 -DryRun
# where <skill> is the shutdown skill's base directory. Windows only. Sleep and
# hibernation are the sleep skill's script, not this one.
#
# Run it only when the user asked for a shutdown in the current session, and
# as the last thing the session does. Windows counts down -DelaySeconds first
# and shows a notice, so that somebody at the machine can stop it with
# "shutdown /a". The script stays for the countdown and keeps the machine awake
# through it, so give the call a timeout well above the delay (300 seconds for
# the default delay). A tool call ends after 600 seconds at most, hence the cap
# of 540.
#
# Exit codes: 0 the countdown ran (or, with -DryRun, would run), 10 a Hyper-V
# guest is not off, 11 another Claude Code session still works, or one pauses at
# its usage limit, 12 called off because the watched session works again
# (-StopWhenBusy), 13 the time of the running watchdog has not come, 1 anything
# else. 10, 11 and 13 can also come during the countdown, which is then called
# off. Not 3 or 4: a process that Windows ends at the shutdown can show up as
# one of those.
param(
    # Never less than half a minute: the countdown is the only way to stop it.
    [ValidateRange(30, 540)][int]$DelaySeconds = 120,
    # Why, in one short sentence, for the notice on the screen.
    [ValidateLength(1, 120)][string]$Reason = "The work is finished.",
    # The session that asks. It is not one of the "other sessions".
    [string]$SessionId = $env:CLAUDE_CODE_SESSION_ID,
    # For a watchdog, which acts for a session that had stopped: that session's
    # turn mark (Get-TurnMark). When it changes during the wait, the action is
    # called off (exit code 12). With it, a dry run goes through the wait too.
    [string]$StopWhenBusy,
    # Say what would happen and change nothing.
    [switch]$DryRun
)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot/common.ps1"

# The notice goes to shutdown.exe in quotes; a quote inside would end it early.
$Reason = $Reason.Replace('"', "'")

# A shutdown ends every other session too, with what it has not saved.
$refusal = Get-Refusal -WaitForOthers
if ($refusal) {
    "refused: $($refusal.why)"
    exit $refusal.code
}
if ($guestNote) { $guestNote }

if ($DryRun -and -not $StopWhenBusy) {
    "dry run: would shut down after $DelaySeconds seconds; nothing was changed"
    return
}

# Stay for the countdown. Once this call returns, the session is idle, and
# Windows may put an idle machine to sleep in the middle of the countdown; the
# shutdown would then hit whoever wakes it.
Enable-KeepAwake
Stop-OwnWatchdog
if ($DryRun) {
    "dry run: the countdown of $DelaySeconds seconds would start now"
} else {
    # Windows counts down itself and shows the notice. With a delay it closes
    # every open program without asking: unsaved work is lost.
    & shutdown.exe /s /t $DelaySeconds /c "$Reason 'shutdown /a' stops this."
    if ($LASTEXITCODE -ne 0) { throw "shutdown.exe failed with $LASTEXITCODE" }
    "shutting down in $DelaySeconds seconds; 'shutdown /a' stops it"
}
$refusal = Wait-Countdown -WaitForOthers
if ($refusal) {
    if (-not $DryRun) { & shutdown.exe /a 2>&1 | Out-Null }
    "stopped: $($refusal.why); the countdown was called off$(if ($DryRun) { ' (dry run)' })"
    exit $refusal.code
}
if ($DryRun) {
    "dry run: would have shut down now; nothing was changed"
    return
}
Start-Sleep -Seconds 15
"the countdown is over and the machine is still on: it was stopped with 'shutdown /a'"
