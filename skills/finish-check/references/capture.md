# Taking the Pictures

One script for each feature, kept beside the pictures, that takes all of them in one run. It
starts the app on scratch data, reaches each state, takes its picture and stops the app. The app
under test never takes the user's focus, keyboard or mouse, and never shows on their screen.

## Which way for which app

| App | Start | Drive | Picture |
|---|---|---|---|
| Web page, Electron or Tauri front end served by its dev server | headless browser (Playwright) | the browser's own clicks and keys | `page.screenshot()` |
| WPF, WinForms, Win32 | `scripts/hidden-desktop.ps1` | UI Automation | `Save-AppShot` |
| GPUI | `scripts/hidden-desktop.ps1` | `Send-AppClick` and `Send-AppKey`; with `gpui-kit`, its `driver` feature, which finds controls by label | `Save-AppShot`, or `screenshot` of the driver |
| WinUI 3 and others | `scripts/hidden-desktop.ps1`; when the picture is blank, an option of the app that opens every window unactivated and off every monitor | UI Automation | `Save-AppShot` |
| What none of these reaches: installer, tray, real focus, screen scaling | a virtual machine: the `clean-vm-test` skill | | |

On macOS, Linux and phones, take the calls from the stack recipes of `temp-style-editor`
(`../../temp-style-editor/references/stack-recipes.md`).

## Windows

`scripts/App.ps1` starts, sizes, drives and photographs an app; its head lists the calls.

```powershell
. <skill>/scripts/App.ps1
$app = Start-App bin/App.exe '--data', $scratch, '--offscreen'
try {
    Set-AppSize $app 1200 800;  Save-AppShot $app out/normal.png
    Set-AppSize $app 1 1;       Save-AppShot $app out/narrow.png   # the app's smallest size
    Invoke-AppElement $app 'Filter by Tag'; Save-AppShot $app out/open.png
    Set-AppActive $app $false;  Save-AppShot $app out/inactive.png
} finally { Stop-App $app }
```

`pwsh <skill>/scripts/hidden-desktop.ps1 -Script shots.ps1` runs that script on a desktop of its
own, which nobody sees. Run it in the background. Starting the app is
what takes time, a picture about a second: start it once for each data folder or theme, not once for
each picture.

- **WPF comes out blank there** until the app sets
  `RenderOptions.ProcessRenderMode = RenderMode.SoftwareOnly`, behind a development option.
- **WPF menus close at once** on a desktop that is not in front. Open them from a test hook that sets
  `IsOpen` on the popup in the menu's template, about a second after the start, because `Start-App`
  moves the window to the corner of the hidden desktop.
- **A second window can come out blank** until `Set-AppSize` has made it draw.
- **Rounded popups get black corners** in the picture. That is the capture and no fault of the app.
- **A window off every monitor is no replacement:** WPF, WinForms and Win32 still open their popups
  on a monitor, and GPUI moves the window itself back onto one.

## Test hooks

Give the app development options for what a script cannot reach from outside: `--data <folder>`,
`--theme`, `--zoom`, and `--show <state>` for an open menu, a failure, a hover. They stay behind a
debug build or an undocumented option, and are worth keeping: the next feature needs them too. A
.NET app also loads a hook without any change to it, from the `DOTNET_STARTUP_HOOKS` variable.

## Reaching the awkward states

- **long, many, empty:** three data folders that the script writes, not clicks.
- **hover:** `Send-AppHover $app 80 70` reaches GPUI and Win32, not WPF. There a test hook sets the
  state.
- **zoom:** the app's own zoom. In a web page, 200 % is a window of half the width at
  `deviceScaleFactor: 2`.
- **crowded:** open every pane first, then set the smallest size at which they are all still open.
- **failure:** a missing file, a wrong address, a read-only folder.
- **keyboard:** `Send-AppKey $app Tab` moves the focus and shows its ring; `Escape` closes a popup.
- **motion:** three pictures while it opens, about 60 ms apart; the first and the last must differ.
