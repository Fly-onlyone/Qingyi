<#
.SYNOPSIS
  Lists what the docs of a release still owe. Reads the repository through git and changes
  nothing.

.DESCRIPTION
  Four lists, each one for a reader to go through before the tag:

  1. Files that name the previous version and nowhere the new one (a status line, a badge).
  2. Lines that name an older version beside a word of the present ("current", "latest") or
     in a command (git tag, a download address).
  3. Pictures of the docs that were last committed before the last change to the code they
     show, and pictures that no page uses.
  4. Generated docs that were last committed before the last change to the code.

  Without -Ref it reads the working tree, so docs that are not committed yet count. With
  -Ref it reads that commit or tag, which shows what a published release looked like.

  Lists 1 and 2 need a version. A site that has none is checked without -Version. The version
  before it is the newest older tag; -Previous names it where the tags do not: a project
  without tags, or a fork that carries the tags of the project it came from.

  A list is not a verdict. A line may name an old version for a reason; a picture may show a
  page the later commits did not touch. Each entry is changed, or the run says why it stays.

  List 3 counts from the commit that holds the picture. Pictures taken from a build and
  committed later, or on a branch, look older than they are: -PictureBuild names the commit
  of that build, and they are counted from it.

.EXAMPLE
  pwsh -NoProfile -File docs-check.ps1 -Version 1.4.0 -Pictures docs/guide/assets -App crates/app

.EXAMPLE
  pwsh -NoProfile -File docs-check.ps1 -Version 1.4.0 -Pictures docs/guide/assets -App crates/app `
      -PictureBuild 3f2a91c

.EXAMPLE
  pwsh -NoProfile -File docs-check.ps1 -Pictures static/images -App src

.EXAMPLE
  pwsh -NoProfile -File docs-check.ps1 -Version 7.1.0 -Previous 7.0.0

.EXAMPLE
  pwsh -NoProfile -File docs-check.ps1 -Version 1.4.0 -Ref v1.4.0 -Pictures docs/guide/assets `
      -App crates/app -Generated docs/api -Code crates -History CHANGELOG.md,docs/releases
#>
[CmdletBinding()]
param(
    # The version being released, with or without a leading "v". Without it, lists 1 and 2
    # are left out.
    [string]$Version,
    # The version released before it, when the tags do not tell. Older versions are then not
    # taken from the tags at all.
    [string]$Previous,
    # The repository. Any folder inside it works.
    [string]$Repo = '.',
    # A commit or tag to read. Without it: the working tree, and HEAD for the history.
    [string]$Ref,
    # The files that are docs, as git pathspecs.
    [string[]]$Docs = @('*.md', '*.mdx'),
    # Docs that name old versions by design: left out of lists 1 and 2.
    [string[]]$History = @('CHANGELOG*', 'HISTORY*', 'docs/releases'),
    # The folders of the docs' pictures.
    [string[]]$Pictures,
    # The code the pictures show.
    [string[]]$App,
    # The commit of the build the pictures of this release were taken from. A picture
    # committed on a branch, or after later commits to the code, is then counted from this
    # commit, not from its own. A picture committed before that build is counted as always.
    [string]$PictureBuild,
    # Docs a tool writes from the code, and that code (default: -App).
    [string[]]$Generated,
    [string[]]$Code,
    # What marks a line of list 2.
    [string]$NowWords = '(?i)(?<![/\w])(status|current|currently|latest|newest|stable)\b|\bgit (tag|checkout|clone)\b|releases/(download|tag)/|badge',
    # Write the lists to this file too.
    [string]$Out
)

$ErrorActionPreference = 'Stop'

# "pwsh -File" hands "a,b" over as one string, so split every list here.
function Split-List([string[]]$Value) {
    @($Value | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}
$Docs = Split-List $Docs
$History = Split-List $History
$Pictures = Split-List $Pictures
$App = Split-List $App
$Generated = Split-List $Generated
$Code = Split-List $Code
if (-not $Code) { $Code = $App }

function Invoke-Git {
    # Returns git's output lines. git grep ends with 1 when nothing matches, so the caller
    # names the exit codes that are fine.
    param([string[]]$GitArgs, [int[]]$Ok = @(0))
    $lines = & git -C $Repo -c core.quotepath=off @GitArgs 2>&1
    if ($LASTEXITCODE -notin $Ok) {
        throw "git $($GitArgs -join ' ') ended with $LASTEXITCODE`: $($lines | Select-Object -First 3)"
    }
    @($lines | ForEach-Object { "$_" })
}

function Get-GitLine([string[]]$GitArgs) {
    # The first line of git's answer, or nothing. A function hands a one-line answer back as
    # a string, and [0] of a string is a character.
    @(Invoke-Git $GitArgs) | Select-Object -First 1
}

function Split-GrepLine([string]$Line, [int]$Parts) {
    # "<ref>:path:line:text" or "path:line:text". A path on Windows holds no colon.
    if ($Ref -and $Line.StartsWith("${Ref}:")) { $Line = $Line.Substring($Ref.Length + 1) }
    $Line.Split([char]':', $Parts)
}

$oldEncoding = [Console]::OutputEncoding
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
try {
    $top = Get-GitLine @('rev-parse', '--show-toplevel')
    $tip = if ($Ref) { $Ref } else { 'HEAD' }
    $where = @(if ($Ref) { $Ref })   # a list also when empty: it is joined to other lists below
    $new = $Version.TrimStart('v')
    $report = [System.Collections.Generic.List[string]]::new()
    $counts = [ordered]@{}

    # ---- 1 and 2: text that names an old version -------------------------------------------
    # @( ) around the whole: an "if" hands a list of one back as a string.
    $older = @(if ($new -and $Previous) { $Previous.TrimStart('v') }
        elseif ($new) {
            Invoke-Git @('tag', '--list') |
                ForEach-Object { if ($_ -match '^v?(\d+(\.\d+){1,3})$') { $Matches[1] } } |
                Where-Object { $_ -ne $new } | Sort-Object { [version]$_ } -Unique
        })
    $last = if ($new -and $Previous) { $older[0] }
    elseif ($new) { $older | Where-Object { [version]$_ -lt [version]$new } | Select-Object -Last 1 }

    $versionGap = if (-not $new) { 'no -Version given' }
    elseif (-not $last) { "no tag names a version older than $new; give -Previous" }
    if ($versionGap) {
        $report.Add("## Version text`n`nNot checked: $versionGap.`n")
    }
    else {
        function Get-Around([string]$Text, [string]$V, [int]$Span) {
            # The text around each place that names the version. 0.8.1 is named by "0.8.1."
            # and "v0.8.1", not by "0.8.10" or "10.8.1".
            foreach ($m in [regex]::Matches($Text, "(?<![\d.])$([regex]::Escape($V))(?!\.?\d)")) {
                $from = [Math]::Max(0, $m.Index - $Span)
                $to = [Math]::Min($Text.Length, $m.Index + $m.Length + $Span)
                $(if ($from) { '...' }) + $Text.Substring($from, $to - $from).Trim() + $(if ($to -lt $Text.Length) { '...' })
            }
        }
        function Test-Named([string]$Text, [string]$V) { [bool](Get-Around $Text $V 0) }
        $grep = @('grep', '-n', '-I', '-F')
        if (-not $Ref) { $grep += '--untracked' }
        foreach ($v in @($older) + $new) { $grep += @('-e', $v) }
        $grep += $where + '--' + $Docs + @($History | ForEach-Object { ":(exclude)$_" })

        $byFile = [ordered]@{}
        foreach ($line in Invoke-Git $grep -Ok 0, 1) {
            $p = Split-GrepLine $line 3
            if ($p.Count -lt 3) { continue }
            $named = @($older | Where-Object { Test-Named $p[2] $_ })
            $hit = [pscustomobject]@{
                Line = [int]$p[1]; Text = $p[2]; Older = $named
                Previous = $named -contains $last; New = (Test-Named $p[2] $new)
            }
            if (-not $hit.Older -and -not $hit.New) { continue }
            if (-not $byFile.Contains($p[0])) { $byFile[$p[0]] = [System.Collections.Generic.List[object]]::new() }
            $byFile[$p[0]].Add($hit)
        }

        $stale = [System.Collections.Generic.List[string]]::new()
        $present = [System.Collections.Generic.List[string]]::new()
        $staleFiles = 0
        foreach ($file in $byFile.Keys) {
            $hits = $byFile[$file]
            $whole = @($hits | Where-Object Previous) -and -not @($hits | Where-Object New)
            if ($whole) { $staleFiles++ }
            foreach ($h in $hits) {
                if ($whole -and $h.Previous) {
                    $stale.Add("- ``${file}:$($h.Line)`` $(@(Get-Around $h.Text $last 80)[0])")
                    continue
                }
                # The word must stand near the version: a long line holds both by chance.
                foreach ($v in $h.Older) {
                    $near = @(Get-Around $h.Text $v 60) | Where-Object { $_ -match $NowWords } | Select-Object -First 1
                    if ($near) { $present.Add("- ``${file}:$($h.Line)`` ($v) $near"); break }
                }
            }
        }
        $counts["files that name $last and not $new"] = $staleFiles
        $counts['lines that name an older version as the present one'] = $present.Count

        $report.Add("## Files that name $last and nowhere $new`n")
        if ($stale.Count) { $report.AddRange($stale) } else { $report.Add('None.') }
        $report.Add("`n## Lines that name an older version beside a word of the present, or in a command`n")
        if ($present.Count) { $report.AddRange($present) } else { $report.Add('None.') }
        $report.Add('')
    }

    # ---- 3: pictures -----------------------------------------------------------------------
    if ($Pictures) {
        $files = if ($Ref) {
            Invoke-Git (@('ls-tree', '-r', '--name-only', $Ref, '--') + $Pictures)
        }
        else {
            Invoke-Git (@('ls-files', '--cached', '--others', '--exclude-standard', '--') + $Pictures) |
                Where-Object { Test-Path -LiteralPath (Join-Path $top $_) }
        }
        $pics = @($files | Where-Object { $_ -match '\.(png|jpe?g|gif|webp|avif|svg)$' } | Sort-Object -Unique)

        # A picture is used when a doc holds its file name, plain or as a web address writes it.
        $usedBy = @{}
        for ($i = 0; $i -lt $pics.Count; $i += 100) {
            $names = @{}
            foreach ($pic in $pics[$i..([Math]::Min($i + 99, $pics.Count - 1))]) {
                $leaf = Split-Path $pic -Leaf
                $names[$leaf] = $leaf
                $names[[uri]::EscapeDataString($leaf)] = $leaf
            }
            $grep = @('grep', '-I', '-o', '-F')
            if (-not $Ref) { $grep += '--untracked' }
            foreach ($n in $names.Keys) { $grep += @('-e', $n) }
            $grep += $where + '--' + $Docs
            foreach ($line in Invoke-Git $grep -Ok 0, 1) {
                $p = Split-GrepLine $line 2
                if ($p.Count -lt 2 -or -not $names.ContainsKey($p[1])) { continue }
                $leaf = $names[$p[1]]
                if (-not $usedBy.ContainsKey($leaf)) { $usedBy[$leaf] = [System.Collections.Generic.SortedSet[string]]::new() }
                $null = $usedBy[$leaf].Add($p[0])
            }
        }
        $unused = @($pics | Where-Object { -not $usedBy.ContainsKey((Split-Path $_ -Leaf)) })
        $counts['pictures no page uses'] = $unused.Count

        if ($App) {
            $dirty = @{}
            if (-not $Ref) {
                foreach ($line in Invoke-Git (@('status', '--porcelain', '--') + $Pictures)) {
                    $dirty[($line.Substring(3) -replace '^.* -> ', '').Trim('"')] = $true
                }
            }
            $build = if ($PictureBuild) {
                @(Invoke-Git @('rev-parse', '--verify', '--quiet', "$PictureBuild^{commit}") -Ok 0, 1) | Select-Object -First 1
            }
            if ($PictureBuild -and -not $build) { throw "-PictureBuild: no commit named '$PictureBuild'." }
            # The commit a picture is counted from: its own, or the build's when the picture
            # was committed after that build was made (its commit is not part of the build).
            $fromOf = @{}
            $behindOf = @{}
            $rows = foreach ($pic in $pics) {
                if ($unused -contains $pic) { continue }
                if ($dirty.ContainsKey($pic)) { continue }
                $commit = Get-GitLine @('log', '-1', '--format=%H %cs', $tip, '--', $pic)
                if (-not $commit) { continue }
                $hash, $date = $commit.Split(' ')
                if (-not $fromOf.ContainsKey($hash)) {
                    $fromOf[$hash] = $hash
                    if ($build) {
                        $null = Invoke-Git @('merge-base', '--is-ancestor', $hash, $build) -Ok 0, 1
                        if ($LASTEXITCODE -eq 1) { $fromOf[$hash] = $build }
                    }
                }
                $from = $fromOf[$hash]
                if (-not $behindOf.ContainsKey($from)) {
                    $behindOf[$from] = [int](Get-GitLine (@('rev-list', '--count', "$from..$tip", '--') + $App))
                }
                if ($behindOf[$from] -gt 0) {
                    [pscustomobject]@{ Picture = $pic; Date = $date; Hash = $from; Behind = $behindOf[$from] }
                }
            }
            $rows = @($rows | Sort-Object @{ Expression = 'Behind'; Descending = $true }, Picture)
            $counts['pictures older than the code they show'] = $rows.Count

            $report.Add("## Pictures committed before the last change to $($App -join ', ')`n")
            if ($build) { $report.Add("Pictures committed after the build $($build.Substring(0, 7)) are counted from that build.`n") }
            if ($rows.Count) {
                $report.Add('| Commits behind | Committed | Picture | Used by |')
                $report.Add('|---|---|---|---|')
                foreach ($r in $rows) {
                    $pages = $usedBy[(Split-Path $r.Picture -Leaf)] -join ', '
                    $report.Add("| $($r.Behind) | $($r.Date) | ``$($r.Picture)`` | $pages |")
                }
                $shown = 20
                $report.Add("`nThe changes since the oldest of them, newest first:`n")
                $log = Invoke-Git (@('log', "--format=%h %cs %s", '-n', "$shown", "$($rows[0].Hash)..$tip", '--') + $App)
                $report.AddRange([string[]]@($log | ForEach-Object { "- $_" }))
                if ($rows[0].Behind -gt $shown) { $report.Add("- ... and $($rows[0].Behind - $shown) more") }
            }
            else { $report.Add('None.') }
            $report.Add('')
        }
        else {
            $report.Add("## Pictures`n`nNo -App given, so the age of the pictures was not compared with the code.`n")
        }

        $report.Add("## Pictures no page uses`n")
        if ($unused.Count) { $report.AddRange([string[]]@($unused | ForEach-Object { "- ``$_``" })) } else { $report.Add('None.') }
        $report.Add('')
    }

    # ---- 4: generated docs -----------------------------------------------------------------
    if ($Generated) {
        if (-not $Code) { throw '-Generated needs -Code or -App: the code the docs are written from.' }
        $report.Add("## Generated docs ($($Generated -join ', '))`n")
        $commit = Get-GitLine (@('log', '-1', '--format=%H %cs', $tip, '--') + $Generated)
        if (-not $commit) {
            $counts['generated docs: commits behind the code'] = 'never committed'
            $report.Add('No commit holds them.')
        }
        else {
            $hash, $date = $commit.Split(' ')
            $behind = [int](Get-GitLine (@('rev-list', '--count', "$hash..$tip", '--') + $Code))
            $counts['generated docs: commits behind the code'] = $behind
            if ($behind) {
                $report.Add("Last committed on $date ($($hash.Substring(0, 7))). Commits to $($Code -join ', ') since then: $behind.`n")
                $log = Invoke-Git (@('log', "--format=%h %cs %s", '-n', '10', "$hash..$tip", '--') + $Code)
                $report.AddRange([string[]]@($log | ForEach-Object { "- $_" }))
            }
            else { $report.Add("Last committed on $date, after the last change to $($Code -join ', ').") }
            if (-not $Ref -and (Invoke-Git (@('status', '--porcelain', '--') + $Generated))) {
                $report.Add("`nThey hold changes that are not committed.")
            }
        }
        $report.Add('')
    }

    $head = [System.Collections.Generic.List[string]]::new()
    $head.Add("# Docs check$(if ($new) { " for $new" }) at $tip$(if (-not $Ref) { ' and the working tree' })`n")
    foreach ($k in $counts.Keys) { $head.Add("- ${k}: $($counts[$k])") }
    # A list that was left out is named, so that nobody reads its absence as "nothing found".
    if ($versionGap) { $head.Add("- text that names an old version: NOT CHECKED, $versionGap") }
    if (-not $Pictures) { $head.Add('- pictures: NOT CHECKED, no -Pictures given') }
    elseif (-not $App) { $head.Add('- age of the pictures: NOT CHECKED, no -App given') }
    if (-not $Generated) { $head.Add('- generated docs: NOT CHECKED, no -Generated given') }
    $head.Add("`nEach entry below is changed, or the docs table of the final message says why it stays.`n")
    $text = (@($head) + @($report)) -join "`n"
    if ($Out) { Set-Content -LiteralPath $Out -Value $text -Encoding utf8 }
    $text
}
finally {
    [Console]::OutputEncoding = $oldEncoding
}
