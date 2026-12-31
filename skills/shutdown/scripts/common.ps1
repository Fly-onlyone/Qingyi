# What the power.ps1 and watchdog.ps1 of the shutdown and the sleep skill share.
# They dot-source this file; it does nothing by itself. The caller has the
# parameters $SessionId, $DelaySeconds, $StopWhenBusy and $DryRun.

# The scripts read back the dates they write. Under the culture of Windows a
# date can come out with other digits, another calendar or other separators.
[cultureinfo]::CurrentCulture = [cultureinfo]::InvariantCulture

$config = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME ".claude" }
$stateFile = Join-Path $config "qingyi-power-watchdog.json"
$logFile = Join-Path $config "qingyi-power-watchdog.log"
$pauseFolder = Join-Path $config "qingyi-power-pauses"
# How many minutes after its time a paused session may still come back, and a
# time that somebody gives counts as just come, not as past.
$pauseMargin = 10
# For how many hours a session that went on after its pause can hold a sleep back
# with the same turn: one window of the usage limit. A turn may also hang.
$backHours = 5

function Format-Time {
    param([DateTime]$Utc)
    $Utc.ToLocalTime().ToString("yyyy-MM-dd HH:mm")
}

# A JSON file, or nothing when there is none. One that stays unreadable is an
# error: taken for "nothing there", it would let the machine go down.
function Read-Json {
    param([string]$Path)
    $problem = "it is empty"
    foreach ($try in 1..5) {
        if (-not (Test-Path -LiteralPath $Path)) { return }
        try {
            $data = [IO.File]::ReadAllText($Path) | ConvertFrom-Json
            if ($null -ne $data) { return $data }
        } catch { $problem = $_.Exception.Message }
        Start-Sleep -Milliseconds 200
    }
    throw "cannot read ${Path}: $problem"
}

# In one step, so that nobody reads half a file.
function Write-Json {
    param([string]$Path, $Data)
    $new = "$Path.$PID.new"
    $Data | ConvertTo-Json | Set-Content -LiteralPath $new
    foreach ($try in 1..5) {
        try { [IO.File]::Move($new, $Path, $true); return } catch { $problem = $_; Start-Sleep -Milliseconds 200 }
    }
    throw $problem
}

# The process that a file belongs to, or nothing when it is gone. A file last
# written before Windows started, or before that process did, is a leftover of an
# earlier process with the same number. A crash can leave one full of zeros.
# Not from the tick count: it leaves out the time asleep, and after a sleep every
# live file would look like a leftover. Of two sources the earlier one counts, and
# with none every file counts as live.
$boot = try {
    @((Get-CimInstance Win32_OperatingSystem).LastBootUpTime, (Get-CimInstance Win32_Process -Filter "ProcessId = 4").CreationDate |
            Where-Object { $_ } | Sort-Object)[0].ToUniversalTime()
} catch { [DateTime]::MinValue }
function Get-Owner {
    param([int]$Id, [string]$Path)
    $written = [IO.File]::GetLastWriteTimeUtc($Path)
    if ($written -lt $boot) { return }
    $process = Get-Process -Id $Id -ErrorAction SilentlyContinue
    # Not every process tells when it started. Such a one counts as the owner.
    try { $started = $process.StartTime.ToUniversalTime() } catch { $started = $written }
    if ($started -le $written) { $process }
}

# The watchdog on record, or nothing when its process is gone or is some other
# program that got the same process id.
function Get-Watchdog {
    if ([IO.File]::GetLastWriteTimeUtc($stateFile) -lt $boot) { return }
    $state = Read-Json $stateFile
    if (-not $state -or -not (Get-Owner $state.pid $stateFile)) { return }
    $process = Get-CimInstance Win32_Process -Filter "ProcessId = $([int]$state.pid)"
    if ($process.CommandLine -like "*watchdog.ps1*") { $state }
}

function Test-TimeAhead {
    param($Watchdog)
    [bool]$Watchdog.notBefore -and [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() -lt $Watchdog.notBefore
}

# A log that cannot be written must not end the watch.
function Add-LogEntry {
    param([string]$Text)
    foreach ($try in 1..5) {
        try { Add-Content -LiteralPath $logFile -Value "$([DateTime]::Now.ToString('yyyy-MM-dd HH:mm:ss')) $Text" -ErrorAction Stop; return } catch { Start-Sleep -Milliseconds 100 }
    }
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

# For a power.ps1 that a session runs itself as its last step: its own watchdog
# would act a second time. Not a step of its own before, since nothing would keep
# the machine awake between the two. Call it after Enable-KeepAwake.
function Stop-OwnWatchdog {
    # With a turn mark it is the watchdog that calls.
    if ($StopWhenBusy) { return }
    $watchdog = Get-Watchdog
    if (-not $watchdog -or $watchdog.sessionId -ne $SessionId) { return }
    Stop-Watchdog $watchdog
    "that was the watchdog of this session; when the action is called off and the request still stands, start it again"
}

# Every running session's record: one file per session, named after its process,
# written by Claude Code.
function Get-LiveSession {
    $folder = Join-Path $config "sessions"
    if (-not (Test-Path $folder)) { throw "there is no $folder" }
    foreach ($file in [IO.Directory]::GetFiles($folder, "*.json")) {
        $id = [IO.Path]::GetFileNameWithoutExtension($file) -as [int]
        if ($id -and -not (Get-Owner $id $file)) { continue }
        $record = Read-Json $file
        if ($record.pid -and (Get-Owner $record.pid $file)) { $record }
    }
}

# Changes with every turn of the session, also with one that is over before
# anybody saw it "busy". "none" when the session does not run.
function Get-TurnMark {
    param($Session)
    if ($Session) { "$($Session.status)/$($Session.statusUpdatedAt)/$($Session.promptedAt)" } else { "none" }
}

# Until when (UTC) a session waits for its usage limit to reset, or nothing.
# Claude Code continues such a session by itself (interactive ones with a
# claude.ai login). The only trace is a line in the transcript: "Usage limit
# reached (dot) set to continue automatically at 11:40am". The wait is over when
# Claude answered after that line, when a line says so, and when the session was
# closed and resumed since. When Claude Code continued the session, it gives the
# time of that.
$waitStarts = '"content":"(Usage limit reached[^"]* continu(e|ing) automatically|Goal paused[^"]* continues automatically|<local-command-stdout>Claude Code will continue automatically)'
$waitEnds = '"content":"(<local-command-stdout>)?(Automatic continue |The automatic continue at )'
$waitGoesOn = '"content":"Usage limit (reset|available again)'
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
        $known = @{ length = $file.Length; said = $null; at = $null }
        # The end is enough: hardly anything is written during a wait.
        $stream = [IO.File]::Open($file.FullName, "Open", "Read", "ReadWrite, Delete")
        try {
            [void]$stream.Seek([Math]::Max(0, $stream.Length - 2MB), "Begin")
            $end = [IO.StreamReader]::new($stream).ReadToEnd()
        } finally { $stream.Dispose() }
        $line = $null
        $back = $false
        if ($end.Contains(" automatically")) {
            foreach ($text in $end.Split("`n")) {
                if ($text -match $waitStarts) { $line = $text; $back = $false }
                elseif ($text -match $waitGoesOn) { $line = $text; $back = $true }
                elseif ($text -match $waitEnds) { $line = $null }
                elseif (-not $back -and $text.Contains('"type":"assistant"') -and $text.Contains('"isSidechain":false') -and
                    -not $text.Contains('"isApiErrorMessage":true') -and -not $text.Contains('"model":"<synthetic>"')) { $line = $null }
            }
        }
        if ($line) {
            $known.said = if ($line -match '"timestamp":"([^"]+)"') { [DateTimeOffset]::Parse($Matches[1]).UtcDateTime } else { $file.LastWriteTimeUtc }
            $formats = [string[]]("h:mmtt", "htt", "H:mm", "MMM d, h:mmtt", "MMM d, htt", "MMM d, H:mm")
            $at = [DateTime]::MinValue
            if ($back) { $known.at = $known.said }
            elseif ($line -match ' automatically at (?<at>(?<day>[A-Z][a-z]{2} \d{1,2}, )?(\d{1,2}(:\d\d)?[ap]m|\d{1,2}:\d\d))' -and
                [DateTime]::TryParseExact($Matches.at, $formats, [cultureinfo]::InvariantCulture, "None", [ref]$at)) {
                # The first such time that is not past. Said in the minute of the
                # reset itself it is just past, also when midnight lies between.
                if (-not $Matches.day) { $at = $known.said.ToLocalTime().Date.AddDays(-1) + $at.TimeOfDay }
                while ($at.ToUniversalTime() -lt $known.said.AddMinutes(-$pauseMargin)) { $at = if ($Matches.day) { $at.AddYears(1) } else { $at.AddDays(1) } }
                $known.at = $at.ToUniversalTime()
            } elseif ($line -match ' automatically shortly') { $known.at = $known.said }
            # No time in it ("when the limit resets"): at most the 5-hour window.
            else { $known.at = $known.said.AddHours(5) }
        }
        $limitWaits[$file.FullName] = $known
    }
    if ($known.at -and [DateTimeOffset]::FromUnixTimeMilliseconds([long]$Session.startedAt).UtcDateTime -le $known.said) { $known.at }
}

# Those of the running sessions that pause and go on by themselves: one that
# Claude Code continues when its usage limit resets, and one that set a timer
# and said so with "watchdog.ps1 -PauseUntil", which leaves a note. A pause ends
# with its session, since the wait and the timer do, and shortly after its time,
# but not before the turn ends in which the session went on (atWork), $backHours at
# most. It never counts for more than a day ahead. Times are UTC.
function Get-PausedSession {
    param($Sessions)
    $now = [DateTime]::UtcNow
    foreach ($session in $Sessions) {
        $pauses = @()
        $path = Join-Path $pauseFolder "$($session.sessionId).json"
        $note = if (Get-Owner $session.pid $path) { Read-Json $path }
        if ($note) {
            $at = [DateTimeOffset]::FromUnixTimeSeconds($note.at).UtcDateTime
            $pauses += @{ at = $at; counts = $at.AddMinutes($note.margin) }
        }
        $at = Get-LimitWait $session
        if ($at) { $pauses += @{ at = $at; counts = $at.AddMinutes($pauseMargin) } }
        if ($session.status -eq "busy") {
            # The session that asks has come back when it does so in a turn.
            if ($session.sessionId -eq $SessionId) { $pauses = @($pauses | Where-Object { $now -lt $_.at }) }
            foreach ($pause in $pauses) {
                $since = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$session.statusUpdatedAt).UtcDateTime
                if ($session.statusUpdatedAt -and $now -ge $pause.at -and $now -lt $pause.at.AddHours($backHours) -and $since -le $pause.counts) {
                    $pause.counts = $now.AddMinutes($pauseMargin)
                    $pause.atWork = $true
                }
            }
        }
        $last = $pauses | Where-Object { $now -lt $_.counts -and $_.at -lt $now.AddHours(24) } | Sort-Object { $_.counts } | Select-Object -Last 1
        if ($last) {
            [pscustomobject]@{
                sessionId = $session.sessionId
                name      = if ($session.name) { $session.name } else { $session.sessionId }
                at        = $last.at
                counts    = $last.counts
                atWork    = [bool]$last.atWork
            }
        }
    }
}

# May the machine go down now? Nothing when it may, else the exit code of
# power.ps1 and why not. The one place that decides it: asked before the
# countdown, all through it, and right before the action. What cannot be read
# counts as no.
#
# Other sessions that work count only with -WaitForOthers: those in a turn
# ("busy"), or between two turns with a background command ("shell"). Sessions
# that a program started (entry point "sdk-..."), such as memory observers, are
# helpers of other tools: they are busy whenever a session is. A session that
# pauses always counts: its timer does not fire on a machine that is down.
$guestNote = $null
function Get-Refusal {
    param([switch]$WaitForOthers)
    try {
        $watchdog = Get-Watchdog
        if ((Test-TimeAhead $watchdog) -and ($DryRun -or -not $watchdog.dryRun)) {
            return @{ code = 13; why = "nothing happens before $($watchdog.notBeforeText): the running watchdog of session $($watchdog.sessionId) has that time" }
        }
        $sessions = @(Get-LiveSession)
        if ($WaitForOthers) {
            $busy = @($sessions | Where-Object { $_.sessionId -ne $SessionId -and $_.status -in "busy", "shell" -and "$($_.entrypoint)" -notlike "sdk*" })
            if ($busy) { return @{ code = 11; why = "another Claude Code session still works ($(($busy | ForEach-Object { if ($_.name) { $_.name } else { $_.sessionId } }) -join ', '))" } }
        }
        $paused = @(Get-PausedSession $sessions)
        if ($paused) { return @{ code = 11; why = "a Claude Code session pauses and goes on by itself ($(($paused | ForEach-Object { "$($_.name) until $(Format-Time $_.at)" }) -join ', '))" } }
    } catch { return @{ code = 11; why = "cannot tell what the sessions do: $($_.Exception.Message)" } }

    # A guest that runs through a sleep or a shutdown is cut off in the middle
    # of its work. Starting, saving and paused guests count too: only "Off" is
    # safe. Get-VM fails without "Hyper-V Administrators" or with the Hyper-V
    # service stopped; an account that cannot list guests cannot have started one.
    if (Get-Command Get-VM -ErrorAction SilentlyContinue) {
        try { $guests = @(Get-VM -ErrorAction Stop | Where-Object { $_.State -ne "Off" }) } catch {
            $guests = @()
            $script:guestNote = "note: Hyper-V guests not checked ($($_.Exception.Message))"
        }
        if ($guests) { return @{ code = 10; why = "a Hyper-V guest is not off ($(($guests | ForEach-Object { "$($_.Name): $($_.State)" }) -join ', ')); stop it first" } }
    }
}

# Wait out the countdown of power.ps1, and look all the time whether the action
# may still run. Gives what calls it off, or nothing.
function Wait-Countdown {
    param([switch]$WaitForOthers)
    $until = [DateTime]::UtcNow.AddSeconds($DelaySeconds)
    while ($true) {
        if ($StopWhenBusy) {
            # The user answered or typed: the work goes on, and nobody may be
            # looking at the notice any more. A session that ended does not work.
            try { $mark = Get-TurnMark (Get-LiveSession | Where-Object { $_.sessionId -eq $SessionId } | Select-Object -First 1) } catch { $mark = "none" }
            if ($mark -notin "none", $StopWhenBusy) { return @{ code = 12; why = "the session works again" } }
        }
        $refusal = Get-Refusal -WaitForOthers:$WaitForOthers
        if ($refusal) { return $refusal }
        if ([DateTime]::UtcNow -ge $until) { return }
        Start-Sleep -Seconds 2
    }
}

# Ask Windows not to put the machine to sleep for lack of input while this
# process lives. The display may still turn off. Without it, Windows sleeps an
# idle machine soon after the session stops.
function Enable-KeepAwake {
    if (-not ("Qingyi.PowerRequest" -as [type])) {
        Add-Type -Namespace Qingyi -Name PowerRequest -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);'
    }
    # ES_CONTINUOUS (0x80000000) and ES_SYSTEM_REQUIRED (0x00000001).
    [void][Qingyi.PowerRequest]::SetThreadExecutionState([uint32]2147483649)
}
