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
    # -PauseUntil; a full date in the past means no wait.
    [string]$NotBefore,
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

# ---- From here to the end: the same as in the shutdown skill's watchdog.ps1. ----
$config = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME ".claude" }
$stateFile = Join-Path $config "qingyi-power-watchdog.json"
$logFile = Join-Path $config "qingyi-power-watchdog.log"
$pauseFolder = Join-Path $config "qingyi-power-pauses"
$power = Join-Path $PSScriptRoot "power.ps1"

function Add-LogEntry {
    param([string]$Text)
    Add-Content -Path $logFile -Value "$([DateTime]::Now.ToString('yyyy-MM-dd HH:mm:ss')) $Text"
}

# A time as the user gives it. A time of day is the next one to come: "01:00"
# said at 22:00 is tomorrow.
function ConvertTo-Time {
    param([string]$Text)
    $culture = [cultureinfo]::InvariantCulture
    $time = [DateTime]::MinValue
    if ([DateTime]::TryParseExact($Text, [string[]]("HH:mm", "H:mm"), $culture, "None", [ref]$time)) {
        $time = [DateTime]::Today + $time.TimeOfDay
        if ($time -le [DateTime]::Now) { $time = $time.AddDays(1) }
        return $time
    }
    if ([DateTime]::TryParseExact($Text, [string[]]("yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm:ss"), $culture, "None", [ref]$time)) { return $time }
    throw "cannot read the time '$Text': write HH:mm (24 hours) or yyyy-MM-dd HH:mm"
}

# The watchdog on record, or $null. A record whose process is gone, or is some
# other program that got the same process id, is cleared.
function Get-Watchdog {
    if (-not (Test-Path $stateFile)) { return $null }
    try { $state = Get-Content $stateFile -Raw | ConvertFrom-Json } catch { Remove-Item $stateFile -Force; return $null }
    $process = Get-CimInstance Win32_Process -Filter "ProcessId = $([int]$state.pid)" -ErrorAction SilentlyContinue
    if (-not $process -or $process.CommandLine -notlike "*watchdog.ps1*") {
        Remove-Item $stateFile -Force
        return $null
    }
    $state
}

function Clear-Watchdog {
    $state = Get-Watchdog
    if (-not $state) { return $false }
    Stop-Process -Id $state.pid -Force -ErrorAction SilentlyContinue
    Remove-Item $stateFile -Force -ErrorAction SilentlyContinue
    Add-LogEntry "stopped (was: $($state.action) for session $($state.sessionId))"
    $true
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

# Run power.ps1 as the watchdog was told to. Gives its lines; its exit code is
# in $LASTEXITCODE: 0 done, 10 a guest is not off, 11 another session still
# works, 12 the watched session worked again during the wait and the action was
# called off. -Probe only asks, with a dry run that returns at once; without it
# the call goes through the wait, also in a dry run.
function Invoke-Power {
    param([switch]$Probe)
    $arguments = @("-NoProfile", "-File", $power) + $passOn +
        @("-DelaySeconds", $DelaySeconds, "-Reason", $Reason, "-SessionId", $SessionId)
    if ($Probe -or $DryRun) { $arguments += "-DryRun" }
    if (-not $Probe) { $arguments += "-StopWhenBusy" }
    & pwsh @arguments 2>&1 | ForEach-Object { "$_".Trim() } | Where-Object { $_ }
}

function Clear-State {
    Remove-Item $stateFile -Force -ErrorAction SilentlyContinue
}

if ($Status) {
    $state = Get-Watchdog
    if (-not $state) { "no watchdog is running" } else {
        "watchdog running (process $($state.pid)): $($state.action) once session $($state.sessionId) has stopped for $($state.idleMinutes) minutes$(if ($state.notBefore) { ", not before $($state.notBefore)" })$(if ($state.dryRun) { ' (dry run)' }); started $($state.startedAt)"
    }
    Get-PausedSession | ForEach-Object { "session $($_.name) pauses until $($_.until); it holds every action back until $($_.counts)" }
    return
}

if ($Stop) {
    if (Clear-Watchdog) { "watchdog stopped" } else { "no watchdog was running" }
    return
}

if (-not $SessionId) { throw "no session to watch: pass -SessionId (CLAUDE_CODE_SESSION_ID is not set)" }

$note = Join-Path $pauseFolder "$SessionId.json"
if ($EndPause) {
    if (Test-Path $note) { Remove-Item $note -Force; "the pause of this session is taken back" } else { "this session had no pause" }
    return
}

if ($PauseUntil) {
    $until = ConvertTo-Time $PauseUntil
    if ($until -le [DateTime]::Now) { throw "the pause would end in the past: $PauseUntil" }
    # A slip in the date must not hold the machine for days.
    if ($until -gt [DateTime]::Now.AddHours(24)) { throw "a pause is at most 24 hours: $PauseUntil" }
    if (-not (Get-LiveSession | Where-Object { $_.sessionId -eq $SessionId })) { throw "session $SessionId is not running here, so its pause would hold nothing" }
    $counts = $until.AddMinutes($PauseMarginMinutes)
    [void](New-Item -ItemType Directory -Force $pauseFolder)
    # Notes whose time is long over have no reader left.
    Get-ChildItem $pauseFolder -Filter *.json | Where-Object { $_.LastWriteTime -lt [DateTime]::Now.AddDays(-2) } | Remove-Item -Force
    [ordered]@{
        at     = ([DateTimeOffset]$until).ToUnixTimeSeconds()
        margin = $PauseMarginMinutes
    } | ConvertTo-Json | Set-Content $note
    "pause noted until $($until.ToString('yyyy-MM-dd HH:mm')): until $($counts.ToString('yyyy-MM-dd HH:mm')) no watchdog and no power.ps1 of another session puts this machine down while this session runs. After that the session counts as stopped, unless it works."
    return
}

# From here on a full date: "22:00" must not move to the next day later.
$earliest = if ($NotBefore) { ConvertTo-Time $NotBefore } else { [DateTime]::MinValue }
$earliestText = if ($NotBefore) { $earliest.ToString("yyyy-MM-dd HH:mm:ss") -replace ":00$" }

if ($Start) {
    if ($GiveUpMinutes -le $IdleMinutes) { throw "-GiveUpMinutes ($GiveUpMinutes) must be more than -IdleMinutes ($IdleMinutes)" }

    # Fail now, in front of the session, not in an hour with nobody there,
    # for what will not change by itself (hibernation that is turned off). A
    # guest that runs now, or another session that works now, is no reason to
    # put the start off: the loop waits for both.
    $check = (Invoke-Power -Probe) -join " "
    $refusal = $LASTEXITCODE
    if ($refusal -notin 0, 10, 11) { throw "not started, power.ps1 would not run: $check" }

    [void](Clear-Watchdog)
    $arguments = @("-NoProfile", "-File", "`"$PSCommandPath`"", "-Run") + $passOn +
        @("-SessionId", $SessionId, "-IdleMinutes", $IdleMinutes, "-GiveUpMinutes", $GiveUpMinutes,
            "-GapSeconds", $GapSeconds, "-DelaySeconds", $DelaySeconds, "-Reason", "`"$($Reason.Replace('"', "'"))`"")
    if ($NotBefore) { $arguments += "-NotBefore", "`"$earliestText`"" }
    if ($DryRun) { $arguments += "-DryRun" }
    $process = Start-Process pwsh -ArgumentList $arguments -WindowStyle Hidden -PassThru
    [ordered]@{
        pid           = $process.Id
        action        = $actionName
        sessionId     = $SessionId
        idleMinutes   = $IdleMinutes
        giveUpMinutes = $GiveUpMinutes
        notBefore     = $earliestText
        dryRun        = [bool]$DryRun
        startedAt     = [DateTime]::Now.ToString("yyyy-MM-dd HH:mm:ss")
    } | ConvertTo-Json | Set-Content $stateFile
    Add-LogEntry "started (process $($process.Id)): $actionName once session $SessionId has stopped for $IdleMinutes minutes$(if ($NotBefore) { ", not before $earliestText" })$(if ($DryRun) { ' (dry run)' })"
    "watchdog started (process $($process.Id)): $($actionName.ToLowerInvariant()) once this session has stopped for $IdleMinutes minutes$(if ($NotBefore) { ", not before $earliestText" }). It keeps the machine awake until then. Stop it with -Stop. Log: $logFile"
    "A question or a permission prompt left open counts as stopped: $IdleMinutes minutes later the action starts$(if ($NotBefore) { ', if the time has come' }). A turn of this session during its wait of $DelaySeconds seconds calls it off."
    if ($refusal -ne 0) { "note: right now power.ps1 would refuse ($check). The watchdog waits for that to pass, up to $GiveUpMinutes minutes after the session stops." }
    return
}

if (-not $Run) { throw "say what to do: -Start, -Stop or -Status" }

# The loop. Its own clock, not the record's: the record's time stamp also moves
# when the session only changes its name.
$stoppedSince = $null   # the session is not in a turn: the time to give up runs
$idleSince = $null      # and no background command runs: the time to act runs
$lastPhase = $null
$lastPause = $null      # the pause of the session at the last look
$refused = $null        # what power.ps1 last refused for, to log it once
$lastLook = [DateTime]::UtcNow
while ($true) {
    Enable-KeepAwake
    $now = [DateTime]::UtcNow
    $pause = ($now - $lastLook).TotalSeconds
    $lastLook = $now

    # The loop stood still: the machine was asleep. Somebody put it to sleep,
    # since this process keeps Windows from doing it for lack of input.
    if ($pause -gt $GapSeconds) {
        $asleep = [int][Math]::Round($pause / 60)
        if ($idleSince) {
            # The session had stopped already, and the machine has rested.
            # Acting now would hit whoever woke it.
            Add-LogEntry "the machine was asleep for $asleep minutes after the session stopped; the request is over, nothing was done"
            Clear-State
            return
        }
        if ($lastPause -and [DateTime]::Now -ge $lastPause.at) {
            # It slept past the time the session was to go on. A limit wait then
            # waits for a key press, and somebody is at the machine.
            Add-LogEntry "the machine was asleep for $asleep minutes, past the time the paused session was to go on; the request is over, nothing was done"
            Clear-State
            return
        }
        Add-LogEntry "the machine was asleep for $asleep minutes while the session worked; still armed"
        if ($stoppedSince) { $stoppedSince = $now }
    }

    $mine = @(Get-LiveSession) | Where-Object { $_.sessionId -eq $SessionId } | Select-Object -First 1
    $phase = if (-not $mine) { "not running" } else { "$($mine.status)" }
    $paused = @(Get-PausedSession)
    $myPause = $paused | Where-Object { $_.sessionId -eq $SessionId } | Select-Object -First 1
    if ($myPause -and $phase -ne "busy") { $phase = "paused until $($myPause.until)" }
    if ($phase -eq "busy") {
        $stoppedSince = $null
        $idleSince = $null
        $refused = $null
    } elseif ($myPause) {
        # It planned to go on: the work is not over. If it does not, it counts
        # as stopped when the note runs out.
        $stoppedSince = $null
        $idleSince = $null
        $refused = $null
        if ($lastPhase -ne $phase) { Add-LogEntry "session pauses until $($myPause.until) and goes on then; not counting before $($myPause.counts)" }
    } elseif ($phase -eq "shell") {
        # Between two turns, with a background command of the session still
        # running. That is work: the session goes on when the command ends.
        $stoppedSince ??= $now
        $idleSince = $null
        if ($lastPhase -ne "shell") { Add-LogEntry "session waits for a background command; not counting" }
    } else {
        $stoppedSince ??= $now
        if (-not $idleSince) {
            $idleSince = $now
            Add-LogEntry "session is $phase; counting $IdleMinutes minutes"
        }
    }
    $lastPhase = $phase
    $lastPause = if ($phase -ne "busy") { $myPause }

    # The time to give up starts when the user's time has come and no other
    # session pauses: both can last longer than -GiveUpMinutes.
    $early = [DateTime]::Now -lt $earliest
    if ($stoppedSince -and ($early -or $paused)) { $stoppedSince = $now }

    if ($early -and $idleSince -and ($now - $idleSince).TotalMinutes -ge $IdleMinutes) {
        $answer = "nothing happens before $earliestText"
        if ($answer -ne $refused) {
            Add-LogEntry "not yet: $answer"
            $refused = $answer
        }
    } elseif ($idleSince -and ($now - $idleSince).TotalMinutes -ge $IdleMinutes) {
        # Ask first, with a dry run: a refusal for a guest or another session
        # is waited out.
        $answer = (Invoke-Power -Probe) -join " "
        $code = $LASTEXITCODE
        if ($code -eq 0) {
            Add-LogEntry "running power.ps1$(if ($DryRun) { ' -DryRun' })"
            Invoke-Power | ForEach-Object { Add-LogEntry "power.ps1: $_" }
            $code = $LASTEXITCODE
            if ($code -eq 12) {
                # Somebody answered or typed during the wait. The request
                # stands: watch on, and count again when the session stops.
                Add-LogEntry "the session works again: the action was called off; still armed"
                $idleSince = $null
                $refused = $null
            } elseif ($code -notin 10, 11) {
                # 0x40010004: Windows ended power.ps1 as the machine went down.
                Add-LogEntry $(if ($code -eq 1073807364) { "power.ps1 was ended by Windows as the machine went down" } else { "power.ps1 ended with $code" })
                Clear-State
                return
            } else {
                $answer = "refused at the last moment (exit code $code)"
            }
        }
        if ($code -in 10, 11) {
            if ($answer -ne $refused) {
                Add-LogEntry "not yet: $answer"
                $refused = $answer
            }
        } elseif ($code -ne 12) {
            Add-LogEntry "power.ps1 would not run (exit code $code): $answer; nothing was done"
            Clear-State
            return
        }
        # The calls took their time; that pause is not a sleep of the machine.
        $lastLook = [DateTime]::UtcNow
    }

    if ($stoppedSince -and ($now - $stoppedSince).TotalMinutes -ge $GiveUpMinutes) {
        $why = if ($phase -eq "shell") { "a background command of the session still runs" } elseif ($refused) { $refused } else { "the session did not stay stopped for $IdleMinutes minutes" }
        Add-LogEntry "gave up $GiveUpMinutes minutes after the session stopped: $why; nothing was done"
        Clear-State
        return
    }

    Start-Sleep -Seconds 20
}
