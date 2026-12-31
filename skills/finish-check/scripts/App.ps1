# Starts a Windows app under test, sizes it, drives it and takes its picture, without the focus,
# the keyboard or the mouse of the user. Dot-source it from the capture script of a feature:
#   . <skill>/scripts/App.ps1
#   $app = Start-App bin/App.exe '--data', $scratch
#   Set-AppSize $app 1200 800
#   Invoke-AppElement $app 'Tags'          # UI Automation: name or automation id
#   Save-AppShot $app out/open.png         # menus and popups of the app included
#   Stop-App $app
# Run that script through hidden-desktop.ps1. An app that comes out blank there has to open its
# windows unactivated and off every monitor by an option of its own.
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing.Common, System.Windows.Forms
Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class AppWin {
    public struct Rect { public int Left, Top, Right, Bottom; }
    delegate bool Each(IntPtr window, IntPtr state);
    [DllImport("user32")] static extern bool EnumWindows(Each each, IntPtr state);
    [DllImport("user32")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
    [DllImport("user32")] static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32", CharSet = CharSet.Unicode)] static extern int GetWindowTextW(IntPtr window, StringBuilder text, int size);
    [DllImport("user32")] public static extern bool GetWindowRect(IntPtr window, out Rect rect);
    [DllImport("dwmapi")] static extern int DwmGetWindowAttribute(IntPtr window, int attribute, out Rect value, int size);
    [DllImport("user32")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
    [DllImport("user32")] public static extern bool PrintWindow(IntPtr window, IntPtr context, uint flags);
    [DllImport("user32")] public static extern bool PostMessageW(IntPtr window, uint message, IntPtr w, IntPtr l);
    [DllImport("user32")] public static extern IntPtr SendMessageW(IntPtr window, uint message, IntPtr w, IntPtr l);
    [DllImport("user32")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
    [DllImport("user32")] public static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32")] static extern IntPtr GetThreadDesktop(uint thread);
    [DllImport("kernel32")] static extern uint GetCurrentThreadId();
    [DllImport("user32", CharSet = CharSet.Unicode)] static extern bool GetUserObjectInformationW(IntPtr item, int index, StringBuilder value, int size, out int needed);
    public static string Desktop() { var name = new StringBuilder(256); int needed; GetUserObjectInformationW(GetThreadDesktop(GetCurrentThreadId()), 2, name, 512, out needed); return name.ToString(); }
    public static string Title(IntPtr window) { var text = new StringBuilder(256); GetWindowTextW(window, text, 256); return text.ToString(); }
    // Without the invisible resize border, where Windows tells it.
    public static Rect Frame(IntPtr window) { Rect r; if (DwmGetWindowAttribute(window, 9, out r, 16) != 0 || r.Right <= r.Left) GetWindowRect(window, out r); return r; }
    // Front to back.
    public static List<IntPtr> Visible(int process) {
        var found = new List<IntPtr>();
        EnumWindows((w, s) => { uint p; GetWindowThreadProcessId(w, out p); Rect r; GetWindowRect(w, out r);
            if (p == process && IsWindowVisible(w) && r.Right - r.Left > 1 && r.Bottom - r.Top > 1) found.Add(w); return true; }, IntPtr.Zero);
        return found; }
}
'@
$null = [AppWin]::SetProcessDpiAwarenessContext([IntPtr]-4) # sizes in real pixels

# Only hidden-desktop.ps1 makes this true. There, and only there, a window may be activated.
$Hidden = [AppWin]::Desktop() -like 'qingyi-look-*'

# The process, once its first titled window is there and has had time to draw.
function Start-App([string]$Exe, [string[]]$Arguments = @(), [int]$TimeoutSec = 30, [int]$SettleMs = 1500) {
    $start = @{ FilePath = (Resolve-Path $Exe).Path; PassThru = $true }
    if ($Arguments) { $start.ArgumentList = $Arguments | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } } }
    $app = Start-Process @start
    $until = (Get-Date).AddSeconds($TimeoutSec)
    while (-not (Get-AppWindow $app)) {
        if ($app.HasExited) { throw "$Exe ended with $($app.ExitCode) before it had a window" }
        if ((Get-Date) -gt $until) { Stop-App $app; throw "$Exe has no window after $TimeoutSec s" }
        Start-Sleep -Milliseconds 100
    }
    if ($Hidden) {
        # On its screen and in front, or menus close at once and popups open somewhere else.
        $null = [AppWin]::SetWindowPos((Get-AppWindow $app), 0, 0, 0, 0, 0, 0x15) # no size, no z-order, no activation
        Set-AppActive $app $true
    }
    Start-Sleep -Milliseconds $SettleMs
    $app
}

# The front window whose title matches; without a title, the front titled one.
function Get-AppWindow($App, [string]$Title = '.') {
    [AppWin]::Visible($App.Id) | Where-Object { [AppWin]::Title($_) -match $Title } | Select-Object -First 1
}

# Returns the size that the app accepted: ask for 1 x 1 to learn its smallest.
function Set-AppSize($App, [int]$Width, [int]$Height, [string]$Title = '.', [int]$SettleMs = 400) {
    $window = Get-AppWindow $App $Title
    $null = [AppWin]::SetWindowPos($window, 0, 0, 0, $Width, $Height, 0x16) # no move, no z-order, no activation
    Start-Sleep -Milliseconds $SettleMs
    $r = [AppWin]::Frame($window)
    "{0}x{1}" -f ($r.Right - $r.Left), ($r.Bottom - $r.Top)
}

# One picture of the window, or with no title of all windows of the app, each where it is.
function Save-AppShot($App, [string]$Path, [string]$Title, [int]$SettleMs = 400) {
    Start-Sleep -Milliseconds $SettleMs
    $windows = if ($Title) { @(Get-AppWindow $App $Title) } else { @([AppWin]::Visible($App.Id)) }
    if (-not $windows) { throw "no window for $Path" }
    [array]::Reverse($windows) # back to front
    $frames = $windows | ForEach-Object { [AppWin]::Frame($_) }
    $left = ($frames.Left | Measure-Object -Minimum).Minimum; $top = ($frames.Top | Measure-Object -Minimum).Minimum
    $width = ($frames.Right | Measure-Object -Maximum).Maximum - $left; $height = ($frames.Bottom | Measure-Object -Maximum).Maximum - $top
    $sheet = [Drawing.Bitmap]::new([int]$width, [int]$height)
    $canvas = [Drawing.Graphics]::FromImage($sheet)
    foreach ($window in $windows) {
        $whole = [AppWin+Rect]::new(); $null = [AppWin]::GetWindowRect($window, [ref]$whole)
        $frame = [AppWin]::Frame($window)
        $shot = [Drawing.Bitmap]::new($whole.Right - $whole.Left, $whole.Bottom - $whole.Top)
        $graphics = [Drawing.Graphics]::FromImage($shot)
        $context = $graphics.GetHdc()
        $null = [AppWin]::PrintWindow($window, $context, 2) # PW_RENDERFULLCONTENT
        $graphics.ReleaseHdc($context); $graphics.Dispose()
        $part = [Drawing.Rectangle]::new($frame.Left - $whole.Left, $frame.Top - $whole.Top, $frame.Right - $frame.Left, $frame.Bottom - $frame.Top)
        $canvas.DrawImage($shot, [Drawing.Rectangle]::new($frame.Left - $left, $frame.Top - $top, $part.Width, $part.Height), $part, 'Pixel')
        $shot.Dispose()
    }
    $canvas.Dispose()
    $null = New-Item -ItemType Directory -Force (Split-Path ([IO.Path]::GetFullPath($Path, $PWD)))
    $sheet.Save([IO.Path]::GetFullPath($Path, $PWD), [Drawing.Imaging.ImageFormat]::Png); $sheet.Dispose()
    "$Path ${width}x${height}"
}

# The element with this name or automation id, in any window of the app.
function Get-AppElement($App, [string]$Name) {
    $either = [Windows.Automation.OrCondition]::new(
        [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::NameProperty, $Name),
        [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::AutomationIdProperty, $Name))
    foreach ($window in [AppWin]::Visible($App.Id)) {
        $found = [Windows.Automation.AutomationElement]::FromHandle($window).FindFirst('Subtree', $either)
        if ($found) { return $found }
    }
    throw "no element '$Name'"
}

# Does what a user does with the element: opens, picks, toggles or presses it, or types -Value.
# A label inside a row or a button stands for that row or button.
function Invoke-AppElement($App, [string]$Name, [string]$Value) {
    $order = if ($PSBoundParameters.ContainsKey('Value')) { 'Value' } else { 'ExpandCollapse', 'SelectionItem', 'Toggle', 'Invoke' }
    $walker = [Windows.Automation.TreeWalker]::ControlViewWalker
    for ($element = Get-AppElement $App $Name; $element; $element = $walker.GetParent($element)) {
        foreach ($kind in $order) {
            $pattern = $null
            if (-not $element.TryGetCurrentPattern(("Windows.Automation.${kind}Pattern" -as [type])::Pattern, [ref]$pattern)) { continue }
            if ($kind -eq 'ExpandCollapse' -and $pattern.Current.ExpandCollapseState -eq 'LeafNode') { continue }
            switch ($kind) {
                Value { $pattern.SetValue($Value) }
                SelectionItem { $pattern.Select() }
                Toggle { $pattern.Toggle() }
                Invoke { $pattern.Invoke() }
                ExpandCollapse {
                    $pattern.Expand(); Start-Sleep -Milliseconds 200
                    if ($pattern.Current.ExpandCollapseState -eq 'Collapsed') { throw "'$Name' did not stay open: open it from a test hook of the app" }
                }
            }
            return
        }
    }
    throw "'$Name' cannot be operated by UI Automation"
}

# Mouse and key messages, for windows without UI Automation (GPUI). Points are client pixels.
function Send-AppClick($App, [int]$X, [int]$Y, [switch]$Right, [string]$Title = '.') {
    $window = Get-AppWindow $App $Title; $point = [IntPtr](($Y -shl 16) -bor $X)
    $down, $up, $key = if ($Right) { 0x204, 0x205, 2 } else { 0x201, 0x202, 1 }
    foreach ($m in @(0x200, 0), @($down, $key), @($up, 0)) { $null = [AppWin]::PostMessageW($window, $m[0], $m[1], $point); Start-Sleep -Milliseconds 40 }
}
function Send-AppHover($App, [int]$X, [int]$Y, [string]$Title = '.') {
    $null = [AppWin]::PostMessageW((Get-AppWindow $App $Title), 0x200, 0, [IntPtr](($Y -shl 16) -bor $X))
}
function Send-AppKey($App, [Windows.Forms.Keys]$Key, [string]$Title = '.') {
    $window = Get-AppWindow $App $Title
    foreach ($m in 0x100, 0x101) { $null = [AppWin]::PostMessageW($window, $m, [int]$Key, 1); Start-Sleep -Milliseconds 40 }
}
function Send-AppText($App, [string]$Text, [string]$Title = '.') {
    $window = Get-AppWindow $App $Title
    foreach ($c in $Text.ToCharArray()) { $null = [AppWin]::PostMessageW($window, 0x102, [int]$c, 1) }
}

# Tells the window that it lost, or got, the focus; no other window is touched.
function Set-AppActive($App, [bool]$Active, [string]$Title = '.') {
    $window = Get-AppWindow $App $Title
    if ($Hidden -and $Active) { $null = [AppWin]::SetForegroundWindow($window) }
    $null = [AppWin]::SendMessageW($window, 0x86, [int]$Active, 0) # WM_NCACTIVATE
    $null = [AppWin]::SendMessageW($window, 0x06, [int]$Active, 0) # WM_ACTIVATE
    $null = [AppWin]::SendMessageW($window, $(if ($Active) { 0x07 } else { 0x08 }), 0, 0) # WM_SETFOCUS, WM_KILLFOCUS
}

function Stop-App($App) {
    if (-not $App.HasExited) { $App.Kill($true); $App.WaitForExit(5000) | Out-Null }
}
