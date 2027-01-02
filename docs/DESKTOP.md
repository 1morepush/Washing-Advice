# Windows desktop

The same app in a window of its own. Back to the [overview](../README.md).

## Download and run

A download appears on the
[releases page](https://github.com/1morepush/Washing-Advice/releases) once a
version has been tagged. If the page is empty, none has been yet: build it from
source, below.

Get `Washing-Advice-windows-x64.zip` and its `.sha256` file, and check that they
match:

```powershell
Get-FileHash Washing-Advice-windows-x64.zip
Get-Content Washing-Advice-windows-x64.zip.sha256
```

Extract the whole ZIP and run `washing_advice.exe`. It contains everything the
app needs, including SQLite and the Visual C++ runtime. Flutter is not required.

The builds are unsigned, so SmartScreen may warn the first time. Continue only if
the file came from the releases page and the checksum matches.

To update, download the newer ZIP and replace the folder. Your wardrobe is kept
elsewhere, so replacing the folder does not touch it. The list of earlier
versions in Settings is for the web app only.

## Build from source

Install Git, Flutter (CI uses 3.47.7), and Visual Studio or its Build Tools with
the **Desktop development with C++** workload. In the same installer, under
individual components, add **C++ ATL** for the newest build tools it lists (x86
and x64). The workload leaves ATL out, and the build stops at a missing
`atlbase.h` without it. This was built with Build Tools 2026.

Put Flutter at a path with no spaces, such as `C:\sdk\flutter`. Its Windows
tooling can fail when the path has one.

In PowerShell, from the repository root:

```powershell
$env:FLUTTER_ROOT = 'C:\sdk\flutter'
$env:PATH = "$env:FLUTTER_ROOT\bin;$env:PATH"
flutter config --enable-windows-desktop
Set-Location app
flutter pub get
flutter build windows --release
```

The app is then in `app\build\windows\x64\runner\Release`. Keep the folder
together: the `.exe` needs the files beside it.

## Keep your build up to date

```powershell
powershell -ExecutionPolicy Bypass -File scripts\update-windows.ps1
```

This downloads the newest code, builds it, and replaces the app in
`build\windows\Washing Advice`, so there is one folder and its path never
changes. If the app is open, it waits for you to close it. Your wardrobe is kept
[somewhere else](#where-your-wardrobe-is) and is not touched, and if the build
fails you keep the app you had.

Add `-Server https://wash.example.com`, with your server's address, and a new
computer does not have to be told where it is.

## What is different

- Navigation is a rail down the side when the window is wide enough.
- **Ctrl+1** to **Ctrl+5** open the places on it, **Ctrl+F** searches the
  wardrobe, and **Esc** goes back.
- Photos are picked from files. There is no camera capture.
- There is no evening reminder.

## Where your wardrobe is

```text
%APPDATA%\1morepush\Washing Advice\
```

The database is `washing_advice.sqlite`, and the photos are in `images`. This is
separate from the web app's wardrobe, which lives in the browser. The Windows app
does not read or change that one.

To have the same wardrobe in both, [link them](SYNC.md#link-your-devices), or save
a backup in one and restore it in the other.
