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
# not off, 11 another Claude Code session pauses until a time it gave, or still
# works (the second only with -WaitForOthers), 12 called off because the
# session works again (-StopWhenBusy), 1 anything else.
param(
    [Parameter(Mandatory)][ValidateSet("Sleep", "Hibernate")][string]$Action,
    # Never less than half a minute: the wait is the only way to stop it.
    [ValidateRange(30, 540)][int]$DelaySeconds = 120,
    # Why, in one short sentence, for the notice on the screen.
    [ValidateLength(1, 120)][string]$Reason = "The work is finished.",
    # Refuse while another Claude Code session still works. Without it only one
    # that waits for a timer of its own counts: a sleep just pauses the rest.
    [switch]$WaitForOthers,
    # The session that asks. It is not one of the "other sessions".
    [string]$SessionId = $env:CLAUDE_CODE_SESSION_ID,
    # For a watchdog, which acts for a session that had stopped: call the
    # action off when that session is in a turn again during the wait (exit
    # code 12). With it, a dry run goes through the wait too.
    [switch]$StopWhenBusy,
    # Say what would happen and change nothing.
    [switch]$DryRun
)
$ErrorActionPreference = "Stop"
$config = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME ".claude" }

# ---- Keep these functions the same as in the shutdown skill's power.ps1. ----
# A guest that runs through a sleep or a shutdown is cut off in the middle of
# its work. Starting, saving and paused guests count too: only "Off" is safe.
function Assert-NoGuest {
    if (-not (Get-Command Get-VM -ErrorAction SilentlyContinue)) { return }
    # Get-VM fails without "Hyper-V Administrators" or with the Hyper-V service
    # stopped. An account that cannot list guests cannot have started one.
    try { $guests = @(Get-VM -ErrorAction Stop) } catch {
        "note: Hyper-V guests not checked ($($_.Exception.Message))"
        return
    }
    $busy = @($guests | Where-Object { $_.State -ne "Off" })
    if ($busy) { throw "a Hyper-V guest is not off ($(($busy | ForEach-Object { "$($_.Name): $($_.State)" }) -join ', ')); stop it first" }
}

# Every running session's record: one file per session, written by Claude Code.
function Get-LiveSession {
    foreach ($file in Get-ChildItem (Join-Path $config "sessions") -Filter *.json -ErrorAction SilentlyContinue) {
        try { $record = Get-Content $file.FullName -Raw | ConvertFrom-Json } catch { continue }
        if ($record.pid -and (Get-Process -Id $record.pid -ErrorAction SilentlyContinue)) { $record }
    }
}

# The running sessions that pause and go on by themselves: a session that waits
# for its usage limit to reset said so with "watchdog.ps1 -PauseUntil", which
# leaves a note with the time. A note holds only while its session runs, since
# the timer that wakes the session ends with it, and only until shortly after
# the time given.
function Get-PausedSession {
    foreach ($session in Get-LiveSession) {
        $note = Join-Path $config "qingyi-power-pauses/$($session.sessionId).json"
        if (-not (Test-Path $note)) { continue }
        try { $pause = Get-Content $note -Raw | ConvertFrom-Json } catch { continue }
        if ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() -lt $pause.holdUntil) {
            [pscustomobject]@{
                sessionId = $session.sessionId
                name      = if ($session.name) { $session.name } else { $session.sessionId }
                until     = $pause.until
                counts    = $pause.counts
            }
        }
    }
}

# A session that pauses needs the machine on at the time it gave, or its timer
# does not fire. So it holds the action back, a sleep too.
function Assert-NoPause {
    param([string]$Except)
    $paused = @(Get-PausedSession | Where-Object { $_.sessionId -ne $Except })
    if ($paused) { throw "another Claude Code session pauses and goes on by itself ($(($paused | ForEach-Object { "$($_.name) until $($_.until)" }) -join ', '))" }
}

# The other sessions that still work: in a turn ("busy"), or between two turns
# with a background command running ("shell"). Sessions that a program started
# (entry point "sdk-..."), such as memory observers and viewers, are helpers of
# other tools: they are busy whenever a session is, and they do not count.
function Get-BusyPeer {
    param([string]$Except)
    Get-LiveSession | Where-Object {
        $_.sessionId -ne $Except -and $_.status -in "busy", "shell" -and "$($_.entrypoint)" -notlike "sdk*"
    }
}

# Whether a session is in a turn again. A watchdog acts for a session that had
# stopped; a turn of it during the wait means that somebody is back.
function Test-SessionBusy {
    param([string]$Id)
    [bool](Get-LiveSession | Where-Object { $_.sessionId -eq $Id -and $_.status -eq "busy" })
}
# ---- End of the shared functions. ----

# Tell whoever sits at the machine. Windows shows nothing of its own before a
# sleep or a hibernation.
function Send-Notice {
    param([string]$Text)
    $msg = Join-Path $env:SystemRoot "System32\msg.exe"
    if (Test-Path $msg) { & $msg * /TIME:$DelaySeconds $Text 2>$null }
}

# What a guest or another session cannot change comes first: a watchdog starts
# in spite of those two, and must still learn at once that hibernation is off.
if ($Action -eq "Hibernate") {
    $power = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Power" -ErrorAction SilentlyContinue
    # Without a value of its own the setting follows its default.
    $enabled = if ($null -ne $power.HibernateEnabled) { $power.HibernateEnabled } else { $power.HibernateEnabledDefault }
    if ($enabled -ne 1) {
        "refused: hibernation is turned off on this machine ('powercfg /hibernate on' from an elevated prompt turns it on); choose Sleep"
        exit 1
    }
}

try { Assert-NoGuest } catch {
    "refused: $($_.Exception.Message)"
    exit 10
}

if ($WaitForOthers) {
    $peers = @(Get-BusyPeer -Except $SessionId)
    if ($peers) {
        $names = ($peers | ForEach-Object { if ($_.name) { $_.name } else { $_.sessionId } }) -join ", "
        "refused: another Claude Code session still works ($names)"
        exit 11
    }
}

$verb = if ($Action -eq "Hibernate") { "hibernate" } else { "sleep" }
try { Assert-NoPause -Except $SessionId } catch {
    "refused: $($_.Exception.Message)"
    exit 11
}

if ($DryRun -and -not $StopWhenBusy) {
    "dry run: would $verb after $DelaySeconds seconds; nothing was changed"
    return
}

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
$until = $waitFrom.AddSeconds($DelaySeconds)
while ([DateTime]::UtcNow -lt $until) {
    Start-Sleep -Seconds 2
    if ($StopWhenBusy -and (Test-SessionBusy -Id $SessionId)) {
        # The user answered or typed: the work goes on.
        "stopped: the session works again, so the $verb was called off$(if ($DryRun) { ' (dry run)' })"
        exit 12
    }
}
if (([DateTime]::UtcNow - $waitFrom).TotalSeconds -gt $DelaySeconds + 60) {
    # The wait took far longer than asked: the machine slept in the middle of
    # it. Once is enough.
    "the machine was already asleep during the wait; it is not put to sleep again"
    return
}
try { Assert-NoGuest } catch {
    "refused: $($_.Exception.Message)"
    exit 10
}
try { Assert-NoPause -Except $SessionId } catch {
    "refused: $($_.Exception.Message)"
    exit 11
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
