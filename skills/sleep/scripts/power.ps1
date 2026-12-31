# Put the computer to sleep or into hibernation, as the user chose:
#   pwsh -NoProfile -File <skill>/scripts/power.ps1 -Action Sleep
#   pwsh -NoProfile -File <skill>/scripts/power.ps1 -Action Hibernate -DryRun
# where <skill> is the sleep skill's base directory. Windows only. A shutdown
# is the shutdown skill's script, not this one.
#
# Run it only when the user asked for that action in the current session, and
# as the last thing the session does. It waits -DelaySeconds first, so that
# somebody at the machine can stop it by ending this script. The wait is inside
# the call, so give the call a timeout well above it (300 seconds for the
# default delay). A tool call ends after 600 seconds at most, hence the cap of
# 540. The call comes back only after the machine has woken, which can be
# hours later: its last line says when, and for how long it was asleep.
#
# Exit codes: 0 done (or, with -DryRun, would be done), 10 a Hyper-V guest is
# not off, 11 a Claude Code session pauses at its usage limit, or another one
# still works (the second only with -WaitForOthers), 12 called off because the
# watched session works again (-StopWhenBusy), 13 the time of the running
# watchdog has not come, 1 anything else. 10, 11 and 13 can also come during the
# wait, which is then called off.
param(
    [Parameter(Mandatory)][ValidateSet("Sleep", "Hibernate")][string]$Action,
    # Never less than half a minute: the wait is the only way to stop it.
    [ValidateRange(30, 540)][int]$DelaySeconds = 120,
    # Why, in one short sentence, for the notice on the screen.
    [ValidateLength(1, 120)][string]$Reason = "The work is finished.",
    # Refuse while another Claude Code session still works. Without it only one
    # that pauses at its usage limit counts: a sleep just pauses the rest.
    [switch]$WaitForOthers,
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
. "$PSScriptRoot/../../shutdown/scripts/common.ps1"

# Tell whoever sits at the machine. Windows shows nothing of its own before a
# sleep or a hibernation.
function Send-Notice {
    param([string]$Text)
    $msg = Join-Path $env:SystemRoot "System32\msg.exe"
    if (Test-Path $msg) { & $msg * /TIME:$DelaySeconds $Text 2>$null }
}

# What does not pass by itself comes first: a watchdog starts in spite of the
# rest, and must still learn at once that hibernation is off.
if ($Action -eq "Hibernate") {
    $power = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Power" -ErrorAction SilentlyContinue
    # Without a value of its own the setting follows its default.
    $enabled = if ($null -ne $power.HibernateEnabled) { $power.HibernateEnabled } else { $power.HibernateEnabledDefault }
    if ($enabled -ne 1) {
        "refused: hibernation is turned off on this machine ('powercfg /hibernate on' from an elevated prompt turns it on); choose Sleep"
        exit 1
    }
}

$verb = if ($Action -eq "Hibernate") { "hibernate" } else { "sleep" }
$refusal = Get-Refusal -WaitForOthers:$WaitForOthers
if ($refusal) {
    "refused: $($refusal.why)"
    exit $refusal.code
}
if ($guestNote) { $guestNote }

if ($DryRun -and -not $StopWhenBusy) {
    "dry run: would $verb after $DelaySeconds seconds; nothing was changed"
    return
}

Enable-KeepAwake
Stop-OwnWatchdog
if ($DryRun) {
    "dry run: the wait of $DelaySeconds seconds would start now"
} elseif ($Action -eq "Hibernate") {
    "hibernating in $DelaySeconds seconds; end this script to stop it"
    Send-Notice "$Reason This computer hibernates in $DelaySeconds seconds."
} else {
    "going to sleep in $DelaySeconds seconds; end this script to stop it"
    Send-Notice "$Reason This computer goes to sleep in $DelaySeconds seconds."
}
$waitFrom = [DateTime]::UtcNow
$refusal = Wait-Countdown -WaitForOthers:$WaitForOthers
if ($refusal) {
    "stopped: $($refusal.why); the $verb was called off$(if ($DryRun) { ' (dry run)' })"
    exit $refusal.code
}
if (([DateTime]::UtcNow - $waitFrom).TotalSeconds -gt $DelaySeconds + 60) {
    # The wait took far longer than asked: the machine slept in the middle of
    # it. Once is enough.
    "the machine was already asleep during the wait; it is not put to sleep again"
    return
}
if ($DryRun) {
    "dry run: would $verb now; nothing was changed"
    return
}

$from = [DateTime]::UtcNow
if ($Action -eq "Hibernate") {
    & shutdown.exe /h
    if ($LASTEXITCODE -ne 0) { throw "shutdown.exe failed with $LASTEXITCODE" }
    # shutdown.exe returns before the machine is down. Wait for the jump of the
    # clock that the hibernation leaves.
    $last = $from
    $jumped = $false
    while (-not $jumped -and ([DateTime]::UtcNow - $from).TotalSeconds -lt 180) {
        Start-Sleep -Seconds 2
        $now = [DateTime]::UtcNow
        $jumped = ($now - $last).TotalSeconds -gt 30
        $last = $now
    }
    if (-not $jumped) { throw "Windows did not hibernate within 3 minutes" }
} else {
    # Not "rundll32 powrprof.dll,SetSuspendState": with hibernation turned
    # on, that hibernates instead. This call comes back when the machine wakes.
    Add-Type -AssemblyName System.Windows.Forms
    $asleep = [System.Windows.Forms.Application]::SetSuspendState([System.Windows.Forms.PowerState]::Suspend, $false, $false)
    if (-not $asleep) { throw "Windows refused to sleep" }
}
"awake again at $([DateTime]::Now.ToString('yyyy-MM-dd HH:mm')), $([int][Math]::Round(([DateTime]::UtcNow - $from).TotalMinutes)) minutes after the machine went down"
