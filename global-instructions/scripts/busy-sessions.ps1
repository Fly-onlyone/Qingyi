# Lists the other Claude Code sessions that work in the checkout of the current folder.
#   busy-sessions.ps1               sessions that are busy in this checkout
#   busy-sessions.ps1 -In <path>    sessions, idle ones too, whose folder is <path> or inside it
param([string]$In)
$live = Get-ChildItem "$HOME/.claude/sessions/*.json" |
    ForEach-Object { Get-Content $_ -Raw | ConvertFrom-Json } |
    Where-Object { $_.pid -and $_.cwd -and $_.sessionId -ne $env:CLAUDE_CODE_SESSION_ID -and (Get-Process -Id $_.pid -ErrorAction SilentlyContinue) -and (Test-Path $_.cwd) }
if ($In) {
    $root = (Resolve-Path $In -ErrorAction Stop).Path.TrimEnd('\', '/')
    $rows = $live | Where-Object { "$((Resolve-Path $_.cwd).Path.TrimEnd('\', '/'))\".StartsWith("$root\", 'OrdinalIgnoreCase') }
} else {
    $me = git rev-parse --show-toplevel
    if (-not $me) { exit 1 }
    $rows = $live | Where-Object { $_.status -ne 'idle' -and (git -C $_.cwd rev-parse --show-toplevel 2>$null) -eq $me }
}
if ($rows) { $rows | Select-Object name, pid, status, cwd | Format-Table -AutoSize } else { 'no other session' }
exit 0
