# The host's memory, for a job that ran short of it: what is available, who
# holds it, and room made without closing anything.
#   pwsh memory.ps1                  the numbers and the largest holders
#   pwsh memory.ps1 -Need 4096       make room for 4096 MB; exit 0 when it is
#                                    there, 2 when it is not
#   pwsh memory.ps1 -Trim            trim working sets now; -Everything also
#                                    trims the program whose window is in front
#
# Windows only. It reads, and it trims working sets (EmptyWorkingSet): Windows
# keeps the pages and gives them back when a program touches them. It closes
# nothing, changes no setting and needs no elevation.
#
# The functions are those of the clean-vm-test skill (Get-HostMemory,
# Request-HostMemory, Clear-HostWorkingSet, Get-HostMemoryUser in Vm.ps1), which
# also uses them to start a guest. Change them there.
param(
    # Memory the job needs, in MB.
    [int]$Need = 0,
    [switch]$Trim,
    [switch]$Everything,
    # How many holders to list.
    [int]$Top = 8
)
$ErrorActionPreference = "Stop"
if (-not $IsWindows) {
    "memory.ps1 is for Windows; on this system, read the memory with the system's own tools"
    exit 1
}
. (Join-Path $PSScriptRoot "..\..\clean-vm-test\scripts\Vm.ps1")

function Show-Memory {
    $m = Get-HostMemory
    $total = [int]((Get-CimInstance Win32_OperatingSystem).TotalVisibleMemorySize / 1KB)
    # Without the performance counters there is no split into free and standby.
    $parts = if ($null -ne $m.FreeMb) { " (free {0:n0}, standby {1:n0}; {2:n0} more once written to disk)" -f $m.FreeMb, $m.StandbyMb, $m.ModifiedMb }
    "available  {0:n0} MB of {1:n0} MB{2}" -f $m.AvailableMb, $total, $parts
    $share = if ($m.CommitLimitMb) { [int](100 * $m.CommitMb / $m.CommitLimitMb) } else { 0 }
    "commit     {0:n0} MB of {1:n0} MB ({2}%)" -f $m.CommitMb, $m.CommitLimitMb, $share
    if ($share -ge 90) {
        "           the commit limit is near: programs fail to allocate although memory is available. A trim does not help; a smaller job does."
    }
    "holders    " + ((Get-HostMemoryUser -Top $Top | ForEach-Object { "{0} {1:n0} MB{2}" -f $_.Name, $_.Mb, $(if ($_.Count -gt 1) { " ($($_.Count))" }) }) -join " | ")
}

if ($Trim) {
    $result = Clear-HostWorkingSet -IncludeForeground:$Everything
    "trimmed    {0} processes: {1:n0} -> {2:n0} MB available{3}" -f $result.Trimmed, $result.BeforeMb, $result.AfterMb, $(if ($result.Left) { "; left alone: $($result.Left), the program in front" })
}
$enough = $true
if ($Need -gt 0) {
    $have = Request-HostMemory -NeedMb $Need
    $enough = $have -ge $Need
    "need       {0:n0} MB: {1}" -f $Need, $(if ($enough) { "there" } else { "{0:n0} MB short after trimming every working set" -f ($Need - $have) })
}
Show-Memory
exit $(if ($enough) { 0 } else { 2 })
