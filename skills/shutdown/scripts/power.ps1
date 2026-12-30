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
# Exit codes: 0 the countdown runs (or, with -DryRun, would run), 10 a Hyper-V
# guest is not off, 11 another Claude Code session still works or pauses at its
# usage limit, 12 called off because the session works again (-StopWhenBusy),
# 1 anything else. Not 3 or 4:
# a process that Windows ends at the shutdown can show up as one of those.
param(
    # Never less than half a minute: the countdown is the only way to stop it.
    [ValidateRange(30, 540)][int]$DelaySeconds = 120,
    # Why, in one short sentence, for the notice on the screen.
    [ValidateLength(1, 120)][string]$Reason = "The work is finished.",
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

# ---- Keep these functions the same as in the sleep skill's power.ps1. ----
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

# Until when a session waits for its usage limit to reset, or $null. Claude Code
# continues such a session by itself (interactive ones with a claude.ai login),
# and says so with a line in the transcript, which is the only trace: "Usage
# limit reached (dot) set to continue automatically at 11:40am". The wait is over
# when Claude answered after that line, when it was cancelled, and when the
# session was closed and resumed since.
$limitWaits = @{}
function Get-LimitWait {
    param($Session)
    $projects = Join-Path $config "projects"
    if (-not (Test-Path $projects)) { return }
    # Not Get-ChildItem with "projects/*/...": that takes seconds with 200 projects.
    $file = [IO.Directory]::GetDirectories($projects) | ForEach-Object { [IO.FileInfo]"$_/$($Session.sessionId).jsonl" } |
        Where-Object Exists | Sort-Object LastWriteTime | Select-Object -Last 1
    if (-not $file) { return }
    $known = $limitWaits[$file.FullName]
    if (-not $known -or $known.length -ne $file.Length) {
        $line = $null
        # The end is enough: hardly anything is written during a wait.
        $stream = [IO.File]::Open($file.FullName, "Open", "Read", "ReadWrite, Delete")
        try {
            [void]$stream.Seek([Math]::Max(0, $stream.Length - 2MB), "Begin")
            $end = [IO.StreamReader]::new($stream).ReadToEnd()
        } finally { $stream.Dispose() }
        if ($end.Contains(' automatically at ')) {
            foreach ($text in $end.Split("`n")) {
                if ($text.Contains(' automatically at ') -and $text -match '"content":"(Usage limit reached|<local-command-stdout>Claude Code will continue automatically)') {
                    $line = $text
                } elseif ($text -match '"content":"(Automatic continue (cancelled|stopped)|Usage limit reset)') {
                    $line = $null
                } elseif ($text.Contains('"type":"assistant"') -and $text.Contains('"isSidechain":false') -and
                    -not $text.Contains('"isApiErrorMessage":true') -and -not $text.Contains('"model":"<synthetic>"')) {
                    $line = $null
                }
            }
        }
        $known = @{ length = $file.Length; said = $null; at = $null }
        if ($line -and $line -match ' automatically at (?<at>(?<day>[A-Z][a-z]{2} \d{1,2}, )?(\d{1,2}(:\d\d)?[ap]m|\d{1,2}:\d\d))') {
            $day = $Matches.day
            $at = [DateTime]::MinValue
            $formats = [string[]]("h:mmtt", "htt", "H:mm", "MMM d, h:mmtt", "MMM d, htt", "MMM d, H:mm")
            if ([DateTime]::TryParseExact($Matches.at, $formats, [cultureinfo]::InvariantCulture, "None", [ref]$at) -and $line -match '"timestamp":"([^"]+)"') {
                $said = [DateTimeOffset]::Parse($Matches[1], [cultureinfo]::InvariantCulture).LocalDateTime
                if (-not $day) { $at = $said.Date + $at.TimeOfDay }
                if ($at -lt $said) { $at = if ($day) { $at.AddYears(1) } else { $at.AddDays(1) } }
                $known.said = $said
                $known.at = $at
            }
        }
        $limitWaits[$file.FullName] = $known
    }
    if ($known.at -and [DateTimeOffset]::FromUnixTimeMilliseconds([long]$Session.startedAt).LocalDateTime -le $known.said) { $known.at }
}

# The running sessions that pause and go on by themselves: one that Claude Code
# continues when its usage limit resets, and one that set a timer and said so
# with "watchdog.ps1 -PauseUntil", which leaves a note. A pause holds only while
# its session runs, since the wait and the timer end with it, only until shortly
# after its time, and never for more than a day ahead.
function Get-PausedSession {
    foreach ($session in Get-LiveSession) {
        $pauses = @()
        $note = Join-Path $config "qingyi-power-pauses/$($session.sessionId).json"
        if (Test-Path $note) {
            try { $pause = Get-Content $note -Raw | ConvertFrom-Json; $pauses += @{ at = [DateTimeOffset]::FromUnixTimeSeconds($pause.at).LocalDateTime; margin = $pause.margin } } catch { $pause = $null }
        }
        if ($session.status -ne "busy") {
            try { $at = Get-LimitWait -Session $session; if ($at) { $pauses += @{ at = $at; margin = 10 } } } catch { $at = $null }
        }
        $now = [DateTime]::Now
        $pauses | Where-Object { $now -lt $_.at.AddMinutes($_.margin) -and $_.at -lt $now.AddHours(24) } |
            Sort-Object { $_.at.AddMinutes($_.margin) } | Select-Object -Last 1 | ForEach-Object {
                [pscustomobject]@{
                    sessionId = $session.sessionId
                    name      = if ($session.name) { $session.name } else { $session.sessionId }
                    at        = $_.at
                    until     = $_.at.ToString("yyyy-MM-dd HH:mm")
                    counts    = $_.at.AddMinutes($_.margin).ToString("yyyy-MM-dd HH:mm")
                }
            }
    }
}

# A session that pauses needs the machine on when it is to go on, or its timer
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

# Keep this one the same as in both watchdog.ps1.
# Ask Windows not to put the machine to sleep for lack of input while this
# process lives. The display may still turn off. Without it, Windows sleeps an
# idle machine soon after the session stops, before the watchdog has acted.
function Enable-KeepAwake {
    if (-not ("Qingyi.PowerRequest" -as [type])) {
        Add-Type -Namespace Qingyi -Name PowerRequest -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);'
    }
    # ES_CONTINUOUS (0x80000000) and ES_SYSTEM_REQUIRED (0x00000001).
    [void][Qingyi.PowerRequest]::SetThreadExecutionState([uint32]2147483649)
}

# The notice goes to shutdown.exe in quotes; a quote inside would end it early.
$Reason = $Reason.Replace('"', "'")

try { Assert-NoGuest } catch {
    "refused: $($_.Exception.Message)"
    exit 10
}

# A shutdown ends every other session too, with what it has not saved.
$peers = @(Get-BusyPeer -Except $SessionId)
if ($peers) {
    $names = ($peers | ForEach-Object { if ($_.name) { $_.name } else { $_.sessionId } }) -join ", "
    "refused: another Claude Code session still works ($names); a shutdown would end it"
    exit 11
}

try { Assert-NoPause -Except $SessionId } catch {
    "refused: $($_.Exception.Message)"
    exit 11
}

if ($DryRun -and -not $StopWhenBusy) {
    "dry run: would shut down after $DelaySeconds seconds; nothing was changed"
    return
}

if ($DryRun) {
    "dry run: the countdown of $DelaySeconds seconds would start now"
} else {
    # Windows counts down itself and shows the notice. With a delay it closes
    # every open program without asking: unsaved work is lost.
    & shutdown.exe /s /t $DelaySeconds /c "$Reason 'shutdown /a' stops this."
    if ($LASTEXITCODE -ne 0) { throw "shutdown.exe failed with $LASTEXITCODE" }
    "shutting down in $DelaySeconds seconds; 'shutdown /a' stops it"
}

# Stay for the countdown. Once this call returns, the session is idle, and
# Windows may put an idle machine to sleep in the middle of the countdown; the
# shutdown would then hit whoever wakes it.
Enable-KeepAwake
$until = [DateTime]::UtcNow.AddSeconds($DelaySeconds)
while ([DateTime]::UtcNow -lt $until) {
    Start-Sleep -Seconds 2
    if ($StopWhenBusy -and (Test-SessionBusy -Id $SessionId)) {
        # The user answered or typed: the work goes on, and nobody may be
        # looking at the notice any more.
        if (-not $DryRun) { & shutdown.exe /a 2>&1 | Out-Null }
        "stopped: the session works again, so the countdown was called off$(if ($DryRun) { ' (dry run)' })"
        exit 12
    }
}
if ($DryRun) {
    "dry run: would have shut down now; nothing was changed"
    return
}
Start-Sleep -Seconds 15
"the countdown is over and the machine is still on: it was stopped with 'shutdown /a'"
