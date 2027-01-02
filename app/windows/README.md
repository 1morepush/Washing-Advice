# Windows desktop build

Build the portable app on Windows with Flutter 3.47.7:

```powershell
flutter config --enable-windows-desktop
cd app
flutter pub get
flutter build windows --release
```

The runnable bundle is `build/windows/x64/runner/Release`. The desktop CI job
copies the Visual C++ runtime DLLs into that bundle, starts the app to catch
startup failures, and publishes a zip with a SHA-256 checksum. Version tags
starting with `v` attach both files to a GitHub release.

Windows builds are unsigned. Windows SmartScreen can warn the first time a
downloaded build is opened. Use the release page linked from Settings to get
the latest build. Evening reminders are not available on Windows. Photo capture
uses the file picker, and sharing listing photos saves them through the file
picker.

The Windows database and photo files live in
`%APPDATA%\1morepush\Washing Advice`. What to install, and how the app differs
from the web one, is in [docs/DESKTOP.md](../../docs/DESKTOP.md). Mobile storage locations are unchanged.
