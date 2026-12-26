# Reads the 5-hour and weekly usage limit from the reply headers of the local CLIProxyAPI
# (needs `passthrough-headers: true` there). Each reading is one request of a single token.
#   usage-limit.ps1                 prints the numbers once
#   usage-limit.ps1 -UntilPause     returns when the 5-hour limit reaches -Threshold percent
#   usage-limit.ps1 -UntilReset     returns when it is below -Threshold again and requests are accepted
# The weekly limit is printed but never a reason to pause: it is used until it runs out.
# A refusal counts for both switches, whichever limit caused it.
param(
    [switch]$UntilPause,
    [switch]$UntilReset,
    [int]$Threshold = 95,
    [int]$EverySeconds = 180
)
$ErrorActionPreference = 'Stop'

function Get-Usage {
    $request = @{
        Uri                = "$env:ANTHROPIC_BASE_URL/v1/messages"
        Method             = 'Post'
        ContentType        = 'application/json'
        Body               = '{"model":"claude-haiku-4-5-20251001","max_tokens":1,"messages":[{"role":"user","content":"hi"}]}'
        Headers            = @{ Authorization = "Bearer $env:ANTHROPIC_AUTH_TOKEN"; 'anthropic-version' = '2023-06-01' }
        SkipHttpErrorCheck = $true
        TimeoutSec         = 60
    }
    try { $reply = Invoke-WebRequest @request } catch { return $null }
    $windows = foreach ($name in '5h', '7d') {
        $used = $reply.Headers["anthropic-ratelimit-unified-$name-utilization"]
        $reset = $reply.Headers["anthropic-ratelimit-unified-$name-reset"]
        if ($used -and $reset) {
            [pscustomobject]@{
                Name  = $name
                Used  = [math]::Round(100 * [double]::Parse("$used", [cultureinfo]::InvariantCulture), 1)
                Reset = [DateTimeOffset]::FromUnixTimeSeconds([long]"$reset").LocalDateTime
            }
        }
    }
    # A refusal can come without the numbers, and is itself the sign that a limit is used up.
    $refused = $reply.StatusCode -eq 429 -or
        ($reply.StatusCode -ge 400 -and "$($reply.Content)" -match 'credit balance|usage limit|rate_limit')
    [pscustomobject]@{ Status = [int]$reply.StatusCode; Refused = $refused; Windows = @($windows) }
}

function Format-Usage($usage) {
    if (-not $usage) { return 'no answer from the proxy' }
    $parts = $usage.Windows | ForEach-Object { "$($_.Name) $($_.Used)% (resets $($_.Reset.ToString('ddd HH:mm')))" }
    "$(Get-Date -Format HH:mm) " + ($(if ($parts) { $parts -join ', ' } else { "no numbers, status $($usage.Status)" }))
}

if (-not $UntilPause -and -not $UntilReset) {
    Format-Usage (Get-Usage)
    return
}

while ($true) {
    $usage = Get-Usage
    if ($usage) {
        $full = @($usage.Windows | Where-Object { $_.Name -eq '5h' -and $_.Used -ge $Threshold })
        $blocked = $usage.Refused -or $full.Count -gt 0
        if ($UntilPause -and $blocked) {
            "PAUSE $(Format-Usage $usage)"
            return
        }
        if ($UntilReset -and -not $blocked -and $usage.Status -eq 200) {
            "CONTINUE $(Format-Usage $usage)"
            return
        }
        if ($UntilReset -and $full.Count -gt 0) {
            $seconds = [int]($full[0].Reset - (Get-Date)).TotalSeconds + 60
            # In pieces, because a sleep does not count the time that the computer was asleep.
            Start-Sleep -Seconds ([math]::Clamp($seconds, 60, 600))
            continue
        }
    }
    Start-Sleep -Seconds $EverySeconds
}
