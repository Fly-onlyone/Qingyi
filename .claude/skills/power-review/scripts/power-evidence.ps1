# Gather what happened around the sleep and shutdown skills since a date, from
# three places: the watchdog's log, the Windows System event log, and the
# Claude Code transcripts. Reads only; changes nothing and runs no power script.
#
#   pwsh -NoProfile -File power-evidence.ps1 [-Since 2026-12-15] [-NoTranscripts]
#
# All times are local.
param(
    # Default: the day the 6.5.0 fix was written.
    [datetime]$Since = [datetime]"2026-12-15",
    # The transcript scan is the slow part. Leave it out for a quick look.
    [switch]$NoTranscripts
)
$ErrorActionPreference = "Stop"
$config = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME ".claude" }
$logFile = Join-Path $config "qingyi-power-watchdog.log"
$stateFile = Join-Path $config "qingyi-power-watchdog.json"
$stamp = "MM-dd HH:mm:ss"

# ---- Windows events ----
function Get-SystemEvent {
    param([hashtable]$Filter)
    @(Get-WinEvent -FilterHashtable (@{ LogName = "System"; StartTime = $Since } + $Filter) -ErrorAction SilentlyContinue | Sort-Object TimeCreated)
}
# Shutdowns and restarts, with who asked. The skill's power.ps1 always writes a
# notice that ends in "'shutdown /a' stops this."; an empty notice is the user
# or another program.
$downs = Get-SystemEvent @{ Id = 1074 } | ForEach-Object {
    $notice = "$($_.Properties[5].Value)".Trim() -replace "\s+", " "
    [pscustomobject]@{
        Time    = $_.TimeCreated
        By      = Split-Path "$($_.Properties[0].Value)".Split(" ")[0] -Leaf
        Kind    = "$($_.Properties[4].Value)"
        Notice  = $notice
        BySkill = $notice -like "*'shutdown /a' stops this.*"
    }
}
# Why each sleep began: "System Idle" is Windows itself, "Application API" is a
# program (the sleep skill, or the user's own shortcut), "Button or Lid" a person.
$reasons = Get-SystemEvent @{ ProviderName = "Microsoft-Windows-Kernel-Power"; Id = 42 } | ForEach-Object {
    $reason = if ($_.Message -match "Sleep Reason:\s*(.+)") { $Matches[1].Trim() } else { "?" }
    [pscustomobject]@{ Time = $_.TimeCreated; Reason = $reason }
}
# The real span of each sleep and what woke the machine.
$sleeps = Get-SystemEvent @{ ProviderName = "Microsoft-Windows-Power-Troubleshooter"; Id = 1 } | ForEach-Object {
    $from = ([datetime]$_.Properties[0].Value).ToLocalTime()
    $to = ([datetime]$_.Properties[1].Value).ToLocalTime()
    $near = $reasons | Where-Object { [Math]::Abs(($_.Time - $from).TotalSeconds) -le 30 } | Select-Object -First 1
    $source = if ($_.Message -match "Wake Source:\s*(.+)") { $Matches[1].Trim() } else { "?" }
    [pscustomobject]@{
        From    = $from
        To      = $to
        Minutes = [int][Math]::Round(($to - $from).TotalMinutes)
        Reason  = if ($near) { $near.Reason } else { "?" }
        Wake    = if ($source.Length -gt 60) { $source.Substring(0, 60) + "..." } else { $source }
    }
}

# ---- The watchdog's log, cut into the spans in which one was armed ----
$lines = @()
if (Test-Path $logFile) {
    $lines = @(Get-Content $logFile | ForEach-Object {
            if ($_ -match "^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d) (.*)$") {
                [pscustomobject]@{ Time = [datetime]$Matches[1]; Text = $Matches[2] }
            }
        } | Where-Object { $_.Time -ge $Since })
}
$spans = [System.Collections.Generic.List[object]]::new()
$open = $null
foreach ($line in $lines) {
    if ($line.Text -match "^started \(process (\d+)\): (\w+) once session (\S+)") {
        # A start names the watchdog it replaces (until 6.8.1 a "stopped" line came
        # first). Any other span still open here lost its process without a line.
        if ($open -and $line.Text -match ", in place of process \d+$") { $open.End = $line.Time; $open.Outcome = "replaced by the next one" }
        [void]($line.Text -match "^started \(process (\d+)\): (\w+) once session (\S+)")
        $open = [pscustomobject]@{
            Start = $line.Time; End = $null; Outcome = $null; Action = $Matches[2]; Session = $Matches[3]
            DryRun = $line.Text -like "*(dry run)*"; Lines = [System.Collections.Generic.List[object]]::new()
        }
        $spans.Add($open)
    }
    if (-not $open) { continue }
    $open.Lines.Add($line)
    if ($line.Text -match "^stopped|^power\.ps1 ended|^power\.ps1 was ended|^gave up|the request is over|would not run|^ended on an error") {
        $open.End = $line.Time
        $open.Outcome = $line.Text
        $open = $null
    }
}
$running = $null
if (Test-Path $stateFile) {
    try { $running = Get-Content $stateFile -Raw | ConvertFrom-Json } catch { $running = $null }
    if ($running -and -not (Get-Process -Id $running.pid -ErrorAction SilentlyContinue)) { $running = $null }
}

"POWER EVIDENCE since $($Since.ToString('yyyy-MM-dd HH:mm')) (local time)"
$oldest = Get-WinEvent -LogName System -Oldest -MaxEvents 1 -ErrorAction SilentlyContinue
if ($oldest -and $oldest.TimeCreated -gt $Since) { "note: the Windows event log starts only at $($oldest.TimeCreated.ToString('yyyy-MM-dd HH:mm')); earlier machine events are gone" }
""
"== WATCHDOG NOW =="
if ($running) { "armed: $($running.action) for session $($running.sessionId), process $($running.pid), started $($running.startedAt)$(if ($running.notBeforeText) { ", not before $($running.notBeforeText)" })$(if ($running.dryRun) { ' (dry run)' })" } else { "no watchdog is running" }
""
"== WATCHDOG SPANS ($($spans.Count); log: $logFile) =="
if (-not $spans.Count) { "none in the log since that date" }
foreach ($span in $spans) {
    $flags = @()
    $end = if ($span.End) { $span.End } elseif ($running -and $running.sessionId -eq $span.Session) { Get-Date } else { $null }
    if (-not $span.End) {
        if ($end) { $span.Outcome = "still armed" } else {
            # The process cannot outlive a shutdown: the span ends at the first
            # one after its start, or at the next start in the log.
            $next = $spans | Where-Object { $_.Start -gt $span.Start } | Select-Object -First 1
            $limit = if ($next) { $next.Start } else { Get-Date }
            $down = $downs | Where-Object { $_.Time -ge $span.Start -and $_.Time -le $limit } | Select-Object -First 1
            if ($down) {
                $end = $down.Time
                $span.Outcome = "NO END LINE: the machine went down while it was armed ($($down.Kind) $($down.Time.ToString($stamp)) by $($down.By), $(if ($down.BySkill) { 'the skill' } elseif ($down.Notice) { $down.Notice } else { 'no notice' }))"
            } else {
                $end = $limit
                $span.Outcome = "NO END LINE: its process ended, and no shutdown is on record in that time"
            }
            $flags += "ENDED WITHOUT A LOG LINE"
        }
        $span.End = $end
    }
    ""
    "-- $($span.Start.ToString($stamp)) $($span.Action) for session $($span.Session)$(if ($span.DryRun) { ' (dry run)' })"
    $span.Lines | ForEach-Object { "   $($_.Time.ToString($stamp)) $($_.Text)" }
    "   outcome: $($span.Outcome)"
    if ($span.DryRun) { continue }

    $until = $end.AddMinutes(5)
    $inside = @($sleeps | Where-Object { $_.From -ge $span.Start -and $_.From -le $until })
    foreach ($sleep in $inside) { "   machine slept $($sleep.From.ToString($stamp)) -> $($sleep.To.ToString($stamp)) ($($sleep.Minutes) min; reason: $($sleep.Reason); woke by: $($sleep.Wake))" }
    foreach ($down in @($downs | Where-Object { $_.Time -ge $span.Start -and $_.Time -le $until })) {
        "   machine $($down.Kind) $($down.Time.ToString($stamp)) by $($down.By): $(if ($down.BySkill) { 'the skill: ' + $down.Notice } elseif ($down.Notice) { $down.Notice } else { 'no notice (the user or another program)' })"
        if ($down.BySkill -and ($sleeps | Where-Object { $_.From -ge $down.Time -and ($_.From - $down.Time).TotalMinutes -le 10 })) { $flags += "THE MACHINE SLEPT INSIDE THE SHUTDOWN COUNTDOWN" }
    }
    foreach ($action in @($span.Lines | Where-Object { $_.Text -like "running power.ps1*" })) {
        # The fault of before 6.5.0: the action came as the machine woke.
        $wake = $sleeps | Where-Object { $_.To -le $action.Time -and ($action.Time - $_.To).TotalSeconds -le 180 } | Select-Object -First 1
        if ($wake) { $flags += "ACTION $([int]($action.Time - $wake.To).TotalSeconds) s AFTER A WAKE ($($wake.Minutes) min asleep)" }
        # The fault of 16 Dec: the session had asked the user something, and
        # the action ran on the open question.
        $count = $span.Lines | Where-Object { $_.Time -le $action.Time -and $_.Text -match "^session is (.+); counting" } | Select-Object -Last 1
        if ($count -and $count.Text -like "session is waiting;*") { $flags += "ACTION ON AN OPEN QUESTION (the session waited for the user from $($count.Time.ToString('HH:mm:ss')))" }
    }
    $calledOff = @($span.Lines | Where-Object { $_.Text -like "*the action was called off*" }).Count
    if ($calledOff) { $flags += "ACTION CALLED OFF $calledOff TIME(S): THE SESSION WORKED AGAIN" }
    if ($inside | Where-Object { $_.Reason -eq "System Idle" }) { $flags += "WINDOWS IDLE SLEEP WHILE ARMED (the keep-awake did not hold)" }
    if (@($span.Lines | Where-Object { $_.Text -like "gave up*" })) { $flags += "GAVE UP" }
    if ($flags) { "   FLAGS: $($flags -join '; ')" }
}

""
"== SKILL ACTIONS OUTSIDE A WATCHDOG (power.ps1 run by a session as its last step) =="
$direct = @($downs | Where-Object { $_.BySkill } | Where-Object {
        $time = $_.Time
        -not ($spans | Where-Object { -not $_.DryRun -and $time -ge $_.Start -and $time -le $(if ($_.End) { $_.End.AddMinutes(5) } else { Get-Date }) })
    })
if (-not $direct) { "no shutdown by the skill outside a watchdog span (a sleep by the skill leaves no mark of its own: see the transcripts)" }
foreach ($down in $direct) {
    "$($down.Time.ToString($stamp)) shutdown: $($down.Notice)"
    $sleeps | Where-Object { $_.From -ge $down.Time -and ($_.From - $down.Time).TotalMinutes -le 10 } | ForEach-Object { "   FLAG: the machine slept $($_.From.ToString($stamp)) inside the countdown (reason: $($_.Reason))" }
}

""
"== MACHINE TOTALS =="
"sleeps: $($sleeps.Count) ($((($sleeps | Group-Object Reason | Sort-Object Count -Descending | ForEach-Object { "$($_.Count) $($_.Name)" }) -join ', ')))"
"shutdowns and restarts: $($downs.Count) ($(@($downs | Where-Object BySkill).Count) by the skill, $(@($downs | Where-Object { -not $_.BySkill -and -not $_.Notice }).Count) with no notice)"

if ($NoTranscripts) { return }
""
"== TRANSCRIPTS that ran the scripts or loaded the skills =="
# In a transcript a path is JSON text: its separators are "/" or doubled "\".
$ran = '(sleep|shutdown)(/|\\\\)+scripts(/|\\\\)+(power|watchdog)\.ps1'
# Loaded by the Skill tool, or typed by the user as a slash command.
$loaded = '"skill":\s*"qingyi:(sleep|shutdown)"|<command-name>/?qingyi:(sleep|shutdown)<'
$found = 0
Get-ChildItem (Join-Path $config "projects") -Recurse -Filter *.jsonl -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -ge $Since -and $_.FullName -notmatch "observer-sessions|[\\/]subagents[\\/]" } |
    Sort-Object LastWriteTime | ForEach-Object {
        $calls = @(Select-String -Path $_.FullName -Pattern $ran).Count
        $loads = @(Select-String -Path $_.FullName -Pattern $loaded).Count
        if ($calls -or $loads) {
            $found++
            "$($_.LastWriteTime.ToString($stamp))  script lines: $calls  skill loads: $loads  $($_.FullName)"
        }
    }
if (-not $found) { "none" }
"(a 'script line' is any transcript line that names a script: a call, its result, or a skill text that was loaded. Read the transcript to tell them apart.)"
