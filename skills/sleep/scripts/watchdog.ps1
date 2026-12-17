# Put the computer to sleep or into hibernation when this Claude Code session
# stops working, whatever made it stop: the work is done, the usage limit was
# reached, the session crashed or was closed. For "sleep when you finish or run
# out of usage", where the session may not be there any more to do it itself.
#
#   pwsh -NoProfile -File <skill>/scripts/watchdog.ps1 -Start -Action Sleep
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
# It cannot tell "finished" from "stopped to ask a question": both are a
# session that has stopped. One watchdog at a time, shared with the shutdown
# skill's watchdog: both use the same state file, so -Status and -Stop here see
# a shutdown watchdog too, and -Start replaces one. Windows only.
param(
    [switch]$Start,
    [switch]$Stop,
    [switch]$Status,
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
    # How long after the session stopped the watchdog keeps waiting for what
    # holds the action back (a background command, a guest, another session).
    # Then it ends without acting, and the machine follows its own power plan.
    [ValidateRange(2, 1440)][int]$GiveUpMinutes = 240,
    [ValidateRange(30, 540)][int]$DelaySeconds = 120,
    [ValidateLength(1, 120)][string]$Reason = "The Claude Code session stopped working.",
    # Pass -DryRun on to power.ps1: everything runs, nothing happens to the machine.
    [switch]$DryRun,
    # Internal, for tests: a pause between two looks that is longer than this
    # means the machine was asleep.
    [ValidateRange(1, 3600)][int]$GapSeconds = 120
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
$power = Join-Path $PSScriptRoot "power.ps1"

function Add-LogEntry {
    param([string]$Text)
    Add-Content -Path $logFile -Value "$([DateTime]::Now.ToString('yyyy-MM-dd HH:mm:ss')) $Text"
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
    if (-not $state) { "no watchdog is running"; return }
    "watchdog running (process $($state.pid)): $($state.action) once session $($state.sessionId) has stopped for $($state.idleMinutes) minutes$(if ($state.dryRun) { ' (dry run)' }); started $($state.startedAt)"
    return
}

if ($Stop) {
    if (Clear-Watchdog) { "watchdog stopped" } else { "no watchdog was running" }
    return
}

if (-not $SessionId) { throw "no session to watch: pass -SessionId (CLAUDE_CODE_SESSION_ID is not set)" }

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
    if ($DryRun) { $arguments += "-DryRun" }
    $process = Start-Process pwsh -ArgumentList $arguments -WindowStyle Hidden -PassThru
    [ordered]@{
        pid           = $process.Id
        action        = $actionName
        sessionId     = $SessionId
        idleMinutes   = $IdleMinutes
        giveUpMinutes = $GiveUpMinutes
        dryRun        = [bool]$DryRun
        startedAt     = [DateTime]::Now.ToString("yyyy-MM-dd HH:mm:ss")
    } | ConvertTo-Json | Set-Content $stateFile
    Add-LogEntry "started (process $($process.Id)): $actionName once session $SessionId has stopped for $IdleMinutes minutes$(if ($DryRun) { ' (dry run)' })"
    "watchdog started (process $($process.Id)): $($actionName.ToLowerInvariant()) once this session has stopped for $IdleMinutes minutes. It keeps the machine awake until then. Stop it with -Stop. Log: $logFile"
    "A question or a permission prompt left open counts as stopped: $IdleMinutes minutes later the action starts. A turn of this session during its wait of $DelaySeconds seconds calls it off."
    if ($refusal -ne 0) { "note: right now power.ps1 would refuse ($check). The watchdog waits for that to pass, up to $GiveUpMinutes minutes after the session stops." }
    return
}

if (-not $Run) { throw "say what to do: -Start, -Stop or -Status" }

# The loop. Its own clock, not the record's: the record's time stamp also moves
# when the session only changes its name.
$stoppedSince = $null   # the session is not in a turn: the time to give up runs
$idleSince = $null      # and no background command runs: the time to act runs
$lastPhase = $null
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
        Add-LogEntry "the machine was asleep for $asleep minutes while the session worked; still armed"
        if ($stoppedSince) { $stoppedSince = $now }
    }

    $mine = @(Get-LiveSession) | Where-Object { $_.sessionId -eq $SessionId } | Select-Object -First 1
    $phase = if (-not $mine) { "not running" } else { "$($mine.status)" }
    if ($phase -eq "busy") {
        $stoppedSince = $null
        $idleSince = $null
        $refused = $null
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

    if ($idleSince -and ($now - $idleSince).TotalMinutes -ge $IdleMinutes) {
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
