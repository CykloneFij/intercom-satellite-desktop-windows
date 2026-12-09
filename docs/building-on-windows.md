# Building for Windows

The same sources build for Windows with the Microsoft compiler. Nothing in `src/` had to change:
the app compiles and its tests pass as they are. What differs is how the libraries get there.

## What you need

| Part | Where it comes from |
|---|---|
| Compiler, CMake, Ninja | Visual Studio 2022 Build Tools, with the *Desktop development with C++* workload |
| Qt 6.4 or newer for MSVC 2022 64-bit | the binaries from qt.io (Qt Maintenance Tool, *Qt Multimedia* and *Qt WebSockets* added), or vcpkg |
| FFmpeg for H.264, OpenSSL, pkg-config | vcpkg |

Tell the build where the two library folders are, e.g. in PowerShell:

```powershell
[Environment]::SetEnvironmentVariable('QT_DIR',     'D:\Qt',               'User')
[Environment]::SetEnvironmentVariable('VCPKG_ROOT', 'D:\GIT\tools\vcpkg',  'User')
```

The presets read both variables. One catch: the *Native Tools* prompt sets `VCPKG_ROOT` to the vcpkg
that came with Visual Studio, so set it again inside that window if you keep your own, as in
`set VCPKG_ROOT=D:\GIT\tools\vcpkg`.

## Build

Open *x64 Native Tools Command Prompt for VS 2022* in the source folder, so the compiler is in the
path, and use the preset:

```bat
cmake --preset windows-ninja
cmake --build --preset windows-ninja
ctest --preset windows-ninja
```

The app is `build\intercom-satellite.exe`. Qt's DLLs are not beside it, so either add `%QT_DIR%\bin`
to the path of the window you start it from, or copy them there with Qt's own tool:

```bat
"%QT_DIR%\bin\windeployqt.exe" build\intercom-satellite.exe
```

The FFmpeg and OpenSSL DLLs do land beside the executable, because vcpkg copies them there after
linking.

## Everything through vcpkg

`vcpkg.json` asks vcpkg for FFmpeg, OpenSSL and pkgconf by default. With the manifest feature
`qt-from-vcpkg` it also builds Qt, and the preset `windows-ninja-vcpkg-qt` uses that in place of
`QT_DIR`. That is the route a CI build would take, and it takes patience: vcpkg's `qtmultimedia`
pulls in `qtdeclarative`, which needed hours and 53 GB of scratch space here, and it builds a debug
and a release tree each time unless a triplet with `VCPKG_BUILD_TYPE release` is added.

FFmpeg is asked for with `openh264` rather than `x264`: this app is Apache 2.0 and x264 is GPL, so
openh264 keeps the whole work under one license.

## What is different on Windows

- Settings are in `%APPDATA%\intercom-satellite\settings.conf`. `QStandardPaths` picks that folder
  on its own, so the app needed no change, and Windows already limits it to your own account.
- There is no menu entry, hicolor icon or man page to install, so `cmake --install` only places the
  executable.
- Windows loads a DLL from beside the executable first. Worth knowing: programs such as
  HeadsetControl and KDE Connect ship their own `Qt6*.dll` in a folder that is on the `PATH`, so a Qt
  program started from a plain prompt can end up with the wrong Qt. The tests name the Qt they were
  configured against, and a deployed app carries its own copies.
- A firewall has to let in TCP 2324, TCP 2325 with TLS, and UDP 5353 for mDNS, as on Linux.
- Qt picks its TLS backend from what it can find: with the OpenSSL DLLs beside the executable it uses
  them (OpenSSL 3.5.10 here), and without them it falls back to Windows' Secure Channel. OpenSSL has to
  be there either way, because the app makes its own certificate with `EVP_RSA_gen` and `X509_sign`, and
  vcpkg puts those DLLs beside the executable by itself.
- Windows 11 can block camera and microphone for desktop apps under **Settings → Privacy & security
  → Camera / Microphone**; until they are allowed the app has no camera to open, and the test pattern
  is the way to try video.

## Status here

Tested on Windows 11 with Qt 6.12.1 and MSVC 19.44: the app builds with no change to `src/`, both
tests pass (12 runs of the relay test in a row, and three full `ctest` runs), the window appears, and
Qt Multimedia reports its FFmpeg backend.

Only one change is outside the build files, in `tests/relay_test.cpp`: `dropsTheStreamsWhenNotResumed`
waited for the second tunnel to appear and then read the hello it sends, but the hello arrives a moment
after the connection is taken, so on Windows the read could still see the first tunnel's hello. It waits
for the hello now.

Still to do: a call against a kiosk or `tools/kiosk-sim`, the system tray, an icon for the executable,
and an installer.
