# The watchdog itself. The watchdog.ps1 of the shutdown and of the sleep skill
# dot-source this file with their parameters, and with $actionName, $passOn
# (what goes on unchanged to the loop's process and to power.ps1), $others
# (whether other sessions that work hold the action back), $self (the path of
# that watchdog.ps1) and $power (the path of its power.ps1).
. "$PSScriptRoot/common.ps1"

# A log that cannot be written must not end the watch.
function Add-LogEntry {
    param([string]$Text)
    foreach ($try in 1..5) {
        try { Add-Content -LiteralPath $logFile -Value "$([DateTime]::Now.ToString('yyyy-MM-dd HH:mm:ss')) $Text" -ErrorAction Stop; return } catch { Start-Sleep -Milliseconds 100 }
    }
}

# A time as the user gives it, as UTC. A time of day is the next one to come:
# "01:00" said at 22:00 is tomorrow. One that passed a few minutes ago is not:
# it has just come, also when midnight lies between.
function ConvertTo-Time {
    param([string]$Text, [int]$MaxHours, [DateTime]$Now = [DateTime]::Now)
    $time = [DateTime]::MinValue
    if ([DateTime]::TryParseExact($Text, [string[]]("HH:mm", "H:mm"), [cultureinfo]::InvariantCulture, "None", [ref]$time)) {
        $time = $Now.Date.AddDays(-1) + $time.TimeOfDay
        while ($time.AddMinutes($pauseMargin) -le $Now) { $time = $time.AddDays(1) }
    } elseif (-not [DateTime]::TryParseExact($Text, [string[]]("yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm:ss"), [cultureinfo]::InvariantCulture, "None", [ref]$time)) {
        throw "cannot read the time '$Text': write HH:mm (24 hours) or yyyy-MM-dd HH:mm"
    }
    $time = $time.ToUniversalTime()
    $Now = $Now.ToUniversalTime()
    if ($time.AddMinutes($pauseMargin) -le $Now) { throw "$Text is in the past; it is $(Format-Time $Now) now. Check the date" }
    if ($time -gt $Now.AddHours($MaxHours)) { throw "$Text is more than $MaxHours hours ahead. Check the date" }
    $time
}

function Format-Watchdog {
    param($State)
    "$($State.action) once session $($State.sessionId) has stopped for $($State.idleMinutes) minutes$(if ($State.notBeforeText) { ", not before $($State.notBeforeText)" })$(if ($State.dryRun) { ' (dry run)' })"
}

# End the watchdog, and a countdown that it has begun: power.ps1 is a process of
# its own, and Windows counts down to a shutdown by itself.
function Stop-Watchdog {
    param($State, [switch]$Replaced)
    Stop-Process -Id $State.pid -Force -ErrorAction SilentlyContinue
    $running = @(Get-CimInstance Win32_Process -Filter "ParentProcessId = $([int]$State.pid)" | Where-Object { $_.CommandLine -like "*power.ps1*" })
    $running | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    if ($running -and $State.action -eq "Shutdown" -and -not $State.dryRun) { & shutdown.exe /a 2>&1 | Out-Null }
    if ($Replaced) {
        # The record is the new one's, and so is the line in the log.
        if ($running) { Add-LogEntry "the countdown of process $($State.pid) is called off" }
    } else {
        Remove-Item $stateFile -Force -ErrorAction SilentlyContinue
        Add-LogEntry "stopped (was: $($State.action) for session $($State.sessionId))$(if ($running) { ', and its countdown' })"
    }
    "stopped: $(Format-Watchdog $State)$(if ($running) { '. Its countdown had begun and is called off' })"
}

# Run power.ps1 as the watchdog was told to. Gives its lines; its exit code is
# in $LASTEXITCODE (see power.ps1). -Probe only asks, with a dry run that
# returns at once; with a turn mark the call goes through the countdown, also in
# a dry run.
function Invoke-Power {
    param([switch]$Probe, [string]$Mark)
    $arguments = @("-NoProfile", "-File", $power) + $passOn +
        @("-DelaySeconds", $DelaySeconds, "-Reason", $Reason, "-SessionId", $SessionId)
    if ($Probe -or $DryRun) { $arguments += "-DryRun" }
    if (-not $Probe) { $arguments += "-StopWhenBusy", $Mark }
    & pwsh @arguments 2>&1 | ForEach-Object { "$_".Trim() } | Where-Object { $_ }
}

if ($Status) {
    $state = Get-Watchdog
    if ($state) { "watchdog running (process $($state.pid)): $(Format-Watchdog $state); started $($state.startedAt)" } else { "no watchdog is running" }
    Get-PausedSession (Get-LiveSession) | ForEach-Object { "session $($_.name) pauses until $(Format-Time $_.at); it holds every action back until $(Format-Time $_.counts)" }
    return
}

if ($Stop) {
    $state = Get-Watchdog
    if (-not $state) { "no watchdog was running"; return }
    Stop-Watchdog $state
    if (Test-TimeAhead $state) { "its time is not kept any more: unless the user took it back, run no action before $($state.notBeforeText)" }
    return
}

if (-not $SessionId) { throw "no session to watch: pass -SessionId (CLAUDE_CODE_SESSION_ID is not set)" }

$note = Join-Path $pauseFolder "$SessionId.json"
if ($EndPause) {
    if (Test-Path $note) { Remove-Item $note -Force; "the pause of this session is taken back" } else { "this session had no pause" }
    return
}

if ($PauseUntil) {
    $until = ConvertTo-Time $PauseUntil -MaxHours 24
    if (-not (Get-LiveSession | Where-Object { $_.sessionId -eq $SessionId })) { throw "session $SessionId is not running here, so its pause would hold nothing" }
    [void](New-Item -ItemType Directory -Force $pauseFolder)
    # Notes whose time is long over have no reader left.
    Get-ChildItem $pauseFolder | Where-Object { $_.LastWriteTime -lt [DateTime]::Now.AddDays(-2) } | Remove-Item -Force
    Write-Json $note ([ordered]@{ at = ([DateTimeOffset]$until).ToUnixTimeSeconds(); margin = $PauseMarginMinutes })
    "pause noted until $(Format-Time $until): until $(Format-Time $until.AddMinutes($PauseMarginMinutes)) no watchdog and no power.ps1 puts this machine down while this session runs. After that the session counts as stopped, unless it works."
    return
}

if ($Start) {
    if ($GiveUpMinutes -le $IdleMinutes) { throw "-GiveUpMinutes ($GiveUpMinutes) must be more than -IdleMinutes ($IdleMinutes)" }
    $earliest = if ($NotBefore) { ConvertTo-Time $NotBefore -MaxHours 168 }
    $old = Get-Watchdog
    if ((Test-TimeAhead $old) -and -not $NotBefore -and -not $DropTime) {
        throw "not started: a watchdog with a time runs ($(Format-Watchdog $old)). Give -NotBefore too, with that time or with the user's new one. When the user took the time back, add -DropTime"
    }

    # Fail now, in front of the session, not in an hour with nobody there,
    # for what will not change by itself (hibernation that is turned off). What
    # passes by itself is no reason to put the start off: the loop waits.
    $check = (Invoke-Power -Probe) -join " "
    $refusal = $LASTEXITCODE
    if ($refusal -notin 0, 10, 11, 13) { throw "not started, power.ps1 would not run: $check" }

    # Windows sleeps an idle machine within seconds once nothing keeps it awake:
    # this process does, from before the old loop ends until the new one runs.
    # The old one ends only then: a start that fails must not cost it.
    Enable-KeepAwake
    $arguments = @("-NoProfile", "-File", "`"$self`"", "-Run") + $passOn +
        @("-SessionId", $SessionId, "-IdleMinutes", $IdleMinutes, "-GiveUpMinutes", $GiveUpMinutes,
            "-GapSeconds", $GapSeconds, "-DelaySeconds", $DelaySeconds, "-Reason", "`"$($Reason.Replace('"', "'"))`"")
    if ($earliest) { $arguments += "-NotBeforeUnix", ([DateTimeOffset]$earliest).ToUnixTimeSeconds() }
    if ($DryRun) { $arguments += "-DryRun" }
    $process = Start-Process pwsh -ArgumentList $arguments -WindowStyle Hidden -PassThru
    # The loop writes the record once it runs.
    $deadline = [DateTime]::UtcNow.AddSeconds(90)
    while (($state = Get-Watchdog).pid -ne $process.Id) {
        if ($process.HasExited -or [DateTime]::UtcNow -gt $deadline) {
            Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
            $other = Get-Watchdog
            throw "this watchdog did not start; $(if ($other) { "another one runs: $(Format-Watchdog $other)" } else { 'none is running now' })"
        }
        Start-Sleep -Milliseconds 300
    }
    if ($old) { Stop-Watchdog $old -Replaced }
    "watchdog started (process $($process.Id)): $(Format-Watchdog $state). It keeps the machine awake until then. Stop it with -Stop. Log: $logFile"
    "A question or a permission prompt left open counts as stopped: $IdleMinutes minutes later the action starts$(if ($earliest) { ', if the time has come' }). A turn of this session during its wait of $DelaySeconds seconds calls it off."
    if ($refusal -in 10, 11) { "note: right now power.ps1 would refuse ($check). The watchdog waits for that to pass, up to $GiveUpMinutes minutes after the session stops." }
    return
}

if (-not $Run) { throw "say what to do: -Start, -Stop, -Status, -PauseUntil or -EndPause" }

Enable-KeepAwake
$earliest = [DateTimeOffset]::FromUnixTimeSeconds($NotBeforeUnix).UtcDateTime
$state = [ordered]@{
    pid           = $PID
    action        = $actionName
    sessionId     = $SessionId
    idleMinutes   = $IdleMinutes
    giveUpMinutes = $GiveUpMinutes
    notBefore     = $NotBeforeUnix
    notBeforeText = if ($NotBeforeUnix) { Format-Time $earliest }
    dryRun        = [bool]$DryRun
    startedAt     = [DateTime]::Now.ToString("yyyy-MM-dd HH:mm:ss")
}
$old = Get-Watchdog
Write-Json $stateFile $state
Add-LogEntry "started (process $PID): $(Format-Watchdog $state)$(if ($old) { ", in place of process $($old.pid)" })"

# The loop. Its own clock, not the record's: the record's time stamp also moves
# when the session only changes its name.
$stoppedSince = $null   # the session is not in a turn: the time to give up runs
$idleSince = $null      # and no background command runs: the time to act runs
$idleMark = $null       # the session's turn mark at that time
$lastPhase = $null
$lastPause = $null      # the pause of the session at the last look
$refused = $null        # why the action last had to wait, to log it once
$lastLook = [DateTime]::UtcNow
try { while ($true) {
    Enable-KeepAwake
    # One watchdog at a time: the one on record. Two starts at the same moment
    # would leave two, and -Stop ends only the one it can see.
    try { $holder = Read-Json $stateFile } catch { $holder = $state }
    if ($holder.pid -ne $PID) {
        Add-LogEntry "process $PID ends: $(if ($holder) { "the watchdog on record is process $($holder.pid)" } else { 'its record is gone' })"
        return
    }
    $now = [DateTime]::UtcNow
    $gap = ($now - $lastLook).TotalSeconds
    $lastLook = $now

    # The loop stood still: the machine was asleep. Somebody put it to sleep,
    # since this process keeps Windows from doing it for lack of input.
    if ($gap -gt $GapSeconds) {
        $asleep = [int][Math]::Round($gap / 60)
        # The session had stopped already, or it slept past the time it was to go
        # on (Claude Code then waits for a key press). The machine has rested;
        # acting now would hit whoever woke it.
        $over = if ($idleSince) { " after the session stopped" } elseif ($lastPause -and $now -ge $lastPause.at) { ", past the time the paused session was to go on" }
        if ($over) {
            Add-LogEntry "the machine was asleep for $asleep minutes$over; the request is over, nothing was done"
            break
        }
        Add-LogEntry "the machine was asleep for $asleep minutes while the session worked; still armed"
        if ($stoppedSince) { $stoppedSince = $now }
    }

    try {
        $sessions = @(Get-LiveSession)
        $mine = $sessions | Where-Object { $_.sessionId -eq $SessionId } | Select-Object -First 1
        $mark = Get-TurnMark $mine
        $phase = if ($mine) { "$($mine.status)" } else { "not running" }
        $paused = @(Get-PausedSession $sessions)
        $lastPause = $paused | Where-Object { $_.sessionId -eq $SessionId } | Select-Object -First 1
        if ($lastPause -and $phase -ne "busy") { $phase = "paused until $(Format-Time $lastPause.at)" }
    } catch {
        # Not known is not stopped. The time to give up runs.
        $phase = "unknown"
        $paused = @()
        $problem = $_.Exception.Message
    }
    if ($phase -eq "busy" -or $phase -like "paused*") {
        # In a turn, or it is to go on by itself. If it does not, it counts as
        # stopped when the pause is over.
        $stoppedSince = $null
        $idleSince = $null
        $refused = $null
        if ($phase -ne "busy" -and $lastPhase -ne $phase) { Add-LogEntry "session pauses until $(Format-Time $lastPause.at) and goes on then; not counting before $(Format-Time $lastPause.counts)" }
    } elseif ($phase -in "shell", "unknown") {
        # Between two turns, with a background command of the session still
        # running. That is work: the session goes on when the command ends.
        $stoppedSince ??= $now
        $idleSince = $null
        if ($lastPhase -ne $phase) { Add-LogEntry $(if ($phase -eq "shell") { "session waits for a background command; not counting" } else { "cannot tell what the session does; not counting: $problem" }) }
    } else {
        $stoppedSince ??= $now
        if (-not $idleSince -or $mark -ne $idleMark) {
            $idleSince = $now
            $idleMark = $mark
            Add-LogEntry "session is $phase; counting $IdleMinutes minutes"
        }
    }
    $lastPhase = $phase

    # The time to give up starts when the user's time has come and no other
    # session pauses: both can last longer than -GiveUpMinutes.
    $early = $now -lt $earliest
    if ($stoppedSince -and ($early -or $paused)) { $stoppedSince = $now }

    if ($idleSince -and ($now - $idleSince).TotalMinutes -ge $IdleMinutes) {
        # What holds the action back is waited out.
        $refusal = if ($early) { @{ why = "nothing happens before $($state.notBeforeText)" } } else { Get-Refusal -WaitForOthers:$others }
        if (-not $refusal) {
            Add-LogEntry "running power.ps1$(if ($DryRun) { ' -DryRun' })"
            # A machine short of memory may not start it: that is waited out too.
            try {
                Invoke-Power -Mark $mark | ForEach-Object { $said = $_; Add-LogEntry "power.ps1: $_" }
                $code = $LASTEXITCODE
            } catch {
                $said = "power.ps1 did not start: $($_.Exception.Message)"
                $code = 11
            }
            if ($code -in 10, 11, 13) {
                $refusal = @{ why = $said }
            } elseif ($code -eq 12) {
                # Somebody answered or typed during the wait. The request
                # stands: watch on, and count again when the session stops.
                Add-LogEntry "the session works again: the action was called off; still armed"
                $idleSince = $null
                $refused = $null
            } else {
                # 0x40010004: Windows ended power.ps1 as the machine went down.
                Add-LogEntry $(if ($code -eq 1073807364) { "power.ps1 was ended by Windows as the machine went down" } else { "power.ps1 ended with $code" })
                break
            }
        }
        if ($refusal -and $refusal.why -ne $refused) {
            Add-LogEntry "not yet: $($refusal.why)"
            $refused = $refusal.why
        }
        # The calls took their time; that gap is not a sleep of the machine.
        $lastLook = [DateTime]::UtcNow
    }

    if ($stoppedSince -and ($now - $stoppedSince).TotalMinutes -ge $GiveUpMinutes) {
        $why = if ($phase -eq "shell") { "a background command of the session still runs" } elseif ($phase -eq "unknown") { "cannot tell what the session does" } elseif ($refused) { $refused } else { "the session did not stay stopped for $IdleMinutes minutes" }
        Add-LogEntry "gave up $GiveUpMinutes minutes after the session stopped: $why; nothing was done"
        break
    }

    Start-Sleep -Seconds 20
} } catch { Add-LogEntry "ended on an error, nothing was done: $($_.Exception.Message) ($($_.InvocationInfo.PositionMessage -replace '\s+', ' '))" }
Remove-Item $stateFile -Force -ErrorAction SilentlyContinue
