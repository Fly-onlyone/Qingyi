<#
.SYNOPSIS
Prints the state of pull requests on GitHub: merge state, checks, and who replied.

.DESCRIPTION
For each pull request: state, draft, mergeable, head commit, labels, commits that someone other than the
author pushed, a count of the checks with the failed ones named, and the replies. Replies are sorted by
who wrote them: people other than the author come first with their text, bots come with one line each.
A bot is an account that GitHub marks as type "Bot". Read only: it changes nothing.

Needs the GitHub CLI (gh), logged in.

.PARAMETER Repo
The repository that holds the pull requests, as owner/name.

.PARAMETER Pr
Pull request numbers. Separate several with commas: -Pr 12,15.

.PARAMETER Issue
Issue numbers to print the state and replies of. Optional.

.PARAMETER Since
Show only replies from this day on (UTC), for example 2026-01-31. Default: all replies.

.PARAMETER BodyChars
How many characters of a person's reply to print. Default 400.

.EXAMPLE
pwsh -NoProfile -File pr-status.ps1 -Repo owner/name -Pr 12,15 -Issue 7 -Since 2026-01-31
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Repo,
    [Parameter(Mandatory)][string[]]$Pr,
    [string[]]$Issue = @(),
    [datetime]$Since = [datetime]::MinValue,
    [int]$BodyChars = 400
)

$ErrorActionPreference = 'Stop'
$sinceUtc = [datetime]::SpecifyKind($Since, [DateTimeKind]::Utc)

# With `pwsh -File`, "12,15" arrives as one string, so the numbers are split here.
function ConvertTo-NumberList([string[]]$Values) {
    foreach ($value in $Values) {
        foreach ($part in ($value -split '[,\s]+')) {
            if ($part -match '^#?(\d+)$') { [int]$Matches[1] }
            elseif ($part) { throw "Not a number: '$part'" }
        }
    }
}

function Invoke-Gh([string[]]$GhArgs) {
    $out = & gh @GhArgs
    if ($LASTEXITCODE -ne 0) { throw "gh $($GhArgs -join ' ') failed with exit code $LASTEXITCODE" }
    $out
}

# One object per line, so that a result of several pages still parses.
function Get-GhList([string]$Path, [string]$Fields) {
    $separator = if ($Path.Contains('?')) { '&' } else { '?' }
    $lines = Invoke-Gh @('api', '--paginate', "$Path${separator}per_page=100", '--jq', ".[] | $Fields")
    foreach ($line in $lines) { if ($line) { $line | ConvertFrom-Json } }
}

function ConvertTo-Utc($Value) {
    if ($null -eq $Value -or $Value -eq '') { return $null }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
    [datetime]::Parse([string]$Value, [cultureinfo]::InvariantCulture,
        [Globalization.DateTimeStyles]'AdjustToUniversal, AssumeUniversal')
}

function Format-Day($Value) {
    $utc = ConvertTo-Utc $Value
    if ($utc) { $utc.ToString('yyyy-MM-dd HH:mm') } else { '' }
}

function Format-Text([string]$Text, [int]$Limit) {
    $plain = [regex]::Replace([string]$Text, '(?s)<!--.*?-->', ' ')
    $plain = [regex]::Replace($plain, '\s+', ' ').Trim()
    if ($plain.Length -gt $Limit) { $plain.Substring(0, $Limit) + ' ...' } else { $plain }
}

function Get-FirstLine([string]$Text) {
    $plain = [regex]::Replace([string]$Text, '(?s)<!--.*?-->', '')
    foreach ($line in ($plain -split "`n")) {
        $trimmed = $line.Trim().TrimStart('#').Trim()
        if ($trimmed) { return (Format-Text $trimmed 140) }
    }
    ''
}

function Test-Bot($Reply) { $Reply.type -eq 'Bot' -or $Reply.login -like '*`[bot`]' }

# Prints the replies of one pull request or issue. $AuthorLogin is the person who opened it.
function Write-Replies([object[]]$Replies, [string]$AuthorLogin) {
    $recent = @($Replies | Where-Object { (ConvertTo-Utc $_.at) -ge $sinceUtc } | Sort-Object { ConvertTo-Utc $_.at })
    $people = @($recent | Where-Object { -not (Test-Bot $_) -and $_.login -ne $AuthorLogin })
    $bots = @($recent | Where-Object { Test-Bot $_ })
    $own = @($recent | Where-Object { -not (Test-Bot $_) -and $_.login -eq $AuthorLogin })

    if ($people.Count -eq 0) { '  people: no reply' }
    else {
        "  people: $($people.Count) repl$(if ($people.Count -eq 1) { 'y' } else { 'ies' })"
        foreach ($reply in $people) {
            "    $(Format-Day $reply.at) $($reply.login) ($($reply.kind))"
            "      $(Format-Text $reply.body $BodyChars)"
            "      $($reply.url)"
        }
    }
    foreach ($group in ($bots | Group-Object login)) {
        "  bot $($group.Name): $($group.Count)"
        foreach ($reply in ($group.Group | Select-Object -Last 2)) {
            "    $(Format-Day $reply.at) ($($reply.kind)) $(Get-FirstLine $reply.body)"
        }
    }
    if ($own.Count -gt 0) { "  author: $($own.Count), last $(Format-Day $own[-1].at)" }
}

function Get-IssueReplies([int]$Number) {
    Get-GhList "repos/$Repo/issues/$Number/comments" `
        '{login: .user.login, type: .user.type, at: (.updated_at // .created_at), body: .body, url: .html_url, kind: "comment"}'
}

function Write-PullRequest([int]$Number) {
    $fields = 'number,title,state,isDraft,mergeable,mergeStateStatus,reviewDecision,headRefOid,headRefName,' +
        'baseRefName,updatedAt,mergedAt,mergedBy,author,labels,commits,statusCheckRollup,url'
    $pr = (Invoke-Gh @('pr', 'view', "$Number", '--repo', $Repo, '--json', $fields) | Out-String) | ConvertFrom-Json
    $author = $pr.author.login

    $state = $pr.state
    if ($pr.state -eq 'MERGED') { $state = "MERGED $(Format-Day $pr.mergedAt) by $($pr.mergedBy.login)" }
    elseif ($pr.isDraft) { $state = "$($pr.state) (draft)" }
    ''
    "#$($pr.number) $state | $($pr.title)"
    "  $($pr.url)"
    "  $($pr.headRefName) -> $($pr.baseRefName) | head $($pr.headRefOid.Substring(0, 8)) | updated $(Format-Day $pr.updatedAt)"
    if ($pr.state -eq 'OPEN') {
        $decision = if ($pr.reviewDecision) { $pr.reviewDecision } else { 'none' }
        "  mergeable $($pr.mergeable) ($($pr.mergeStateStatus)) | review decision $decision"
    }
    if ($pr.labels) { "  labels: $(($pr.labels | ForEach-Object name) -join ', ')" }

    # A commit by someone else means the local branch is behind: fetch before any work.
    $others = @($pr.commits | Where-Object { $_.authors -and $_.authors[0].login -and $_.authors[0].login -ne $author })
    foreach ($commit in $others) {
        "  commit by $($commit.authors[0].login): $($commit.oid.Substring(0, 8)) $($commit.messageHeadline)"
    }

    $checks = @($pr.statusCheckRollup | ForEach-Object {
            $result = if ($_.conclusion) { $_.conclusion } elseif ($_.state) { $_.state } else { 'PENDING' }
            [pscustomobject]@{
                Name   = if ($_.name) { $_.name } else { $_.context }
                Result = $result
                Url    = if ($_.detailsUrl) { $_.detailsUrl } else { $_.targetUrl }
            }
        })
    if ($checks.Count -eq 0) { '  checks: none' }
    else {
        $failed = @($checks | Where-Object { $_.Result -in 'FAILURE', 'ERROR', 'TIMED_OUT', 'CANCELLED', 'ACTION_REQUIRED', 'STARTUP_FAILURE' })
        $passed = @($checks | Where-Object { $_.Result -eq 'SUCCESS' }).Count
        $skipped = @($checks | Where-Object { $_.Result -in 'SKIPPED', 'NEUTRAL' }).Count
        $pending = $checks.Count - $failed.Count - $passed - $skipped
        "  checks: $passed passed, $($failed.Count) failed, $pending pending, $skipped skipped"
        foreach ($check in $failed) { "    $($check.Result): $($check.Name)  $($check.Url)" }
    }

    $replies = @(Get-IssueReplies $Number)
    $replies += @(Get-GhList "repos/$Repo/pulls/$Number/reviews" `
            '{login: .user.login, type: .user.type, at: .submitted_at, body: ((.state // "") + ": " + (.body // "")), url: .html_url, kind: "review"}')
    $replies += @(Get-GhList "repos/$Repo/pulls/$Number/comments" `
            '{login: .user.login, type: .user.type, at: (.updated_at // .created_at), body: ((.path // "") + ":" + ((.line // .original_line // 0) | tostring) + " " + (.body // "")), url: .html_url, kind: "line comment"}')
    Write-Replies $replies $author
}

function Write-Issue([int]$Number) {
    $issue = (Invoke-Gh @('issue', 'view', "$Number", '--repo', $Repo, '--json', 'number,title,state,author,labels,updatedAt,url') |
            Out-String) | ConvertFrom-Json
    ''
    "issue #$($issue.number) $($issue.state) | $($issue.title)"
    "  $($issue.url)"
    "  updated $(Format-Day $issue.updatedAt)"
    if ($issue.labels) { "  labels: $(($issue.labels | ForEach-Object name) -join ', ')" }
    Write-Replies @(Get-IssueReplies $Number) $issue.author.login
}

"repository $Repo, $((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm')) UTC"
if ($Since -ne [datetime]::MinValue) { "replies since $($sinceUtc.ToString('yyyy-MM-dd'))" }
foreach ($number in (ConvertTo-NumberList $Pr)) { Write-PullRequest $number }
foreach ($number in (ConvertTo-NumberList $Issue)) { Write-Issue $number }
