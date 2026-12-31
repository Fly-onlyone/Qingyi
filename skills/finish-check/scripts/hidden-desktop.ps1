# Runs a capture script on a Windows desktop of its own. What it starts never shows on the
# user's screen and takes neither the focus nor the mouse, popups included.
#   pwsh hidden-desktop.ps1 -Script shots.ps1 [-TimeoutSec 900]
# Prints the script's output. Exits with the script's exit code, 1 when it throws, 124 after the
# timeout.
#
# Only windows that the processor draws have content there: WinForms, Win32, and WPF once the app
# sets RenderOptions.ProcessRenderMode = RenderMode.SoftwareOnly (behind a development option).
# GPU-drawn windows (GPUI, WinUI 3, Electron) come out blank: start those off every monitor.
param(
    [Parameter(Mandatory)][string]$Script,
    [int]$TimeoutSec = 900
)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System; using System.ComponentModel; using System.Runtime.InteropServices; using System.Text;
public static class HiddenDesktop {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Startup {
        public int size; public string reserved, desktop, title; public int x, y, width, height, columns, rows, fill, flags;
        public short show, reserved2; public IntPtr reserved3, input, output, error; }
    [StructLayout(LayoutKind.Sequential)] struct Started { public IntPtr process, thread; public int processId, threadId; }
    [DllImport("user32", SetLastError = true, CharSet = CharSet.Unicode)] static extern IntPtr CreateDesktopW(string name, IntPtr device, IntPtr mode, int flags, uint access, IntPtr security);
    [DllImport("user32")] public static extern bool CloseDesktop(IntPtr desktop);
    [DllImport("kernel32")] static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool CreateProcessW(string app, StringBuilder command, IntPtr a, IntPtr b, bool inherit, uint flags, IntPtr environment, string folder, ref Startup startup, out Started started);
    public static IntPtr Create(string name) {
        var desktop = CreateDesktopW(name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, IntPtr.Zero); // GENERIC_ALL
        if (desktop == IntPtr.Zero) throw new Win32Exception();
        return desktop; }
    public static int Start(string name, string command, string folder) {
        var startup = new Startup { desktop = "winsta0\\" + name }; startup.size = Marshal.SizeOf(startup); Started started;
        if (!CreateProcessW(null, new StringBuilder(command), IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, folder, ref startup, out started)) throw new Win32Exception(); // CREATE_NO_WINDOW
        CloseHandle(started.process); CloseHandle(started.thread);
        return started.processId; }
}
'@
$name = "qingyi-look-$PID"
$path = (Resolve-Path $Script).Path
$log = New-TemporaryFile
$desktop = [HiddenDesktop]::Create($name)
try {
    # A window-less process has no console to print to: its output goes through a file.
    $inner = "`$ErrorActionPreference='Stop'; `$global:LASTEXITCODE=0; `$code=0; try { & '$($path -replace "'", "''")' *>&1 | Out-File '$log' -Append; `$code=`$LASTEXITCODE } catch { `$_ | Out-File '$log' -Append; `$code=1 }; exit `$code"
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($inner))
    $id = [HiddenDesktop]::Start($name, "`"$([Environment]::ProcessPath)`" -NoProfile -EncodedCommand $encoded", $PWD.Path)
    $process = Get-Process -Id $id
    $null = $process.Handle # keeps the exit code readable
    if ($process.WaitForExit($TimeoutSec * 1000)) { $code = $process.ExitCode } else { $process.Kill($true); $code = 124 }
    Get-Content $log
} finally {
    $null = [HiddenDesktop]::CloseDesktop($desktop)
    Remove-Item $log
}
exit $code
