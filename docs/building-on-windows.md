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

## A folder you can just run

`packaging/windows/deploy.ps1` collects everything the app needs in `build\deploy`:

```powershell
cmake --build --preset windows-ninja
powershell packaging\windows\deploy.ps1
```

Qt's `windeployqt` brings Qt itself, its plugins, the multimedia plugin and the TLS plugins. Then the
FFmpeg and OpenSSL libraries that vcpkg built are copied over Qt's own FFmpeg: Qt ships the same
library versions but without an H.264 encoder, while vcpkg's bring OpenH264 and the TLS library.
That is 29 files and about 57 MB, and `build\deploy\intercom-satellite.exe` starts with nothing else
on the path — it was tried with `PATH` cut down to `C:\Windows\System32;C:\Windows\System32\Wbem`,
and every DLL came from the folder.

The icon inside the executable (`packaging/windows/app.rc`) is drawn from
`resources/icons/intercom-satellite.svg`, the picture the Linux menu entry uses, at 16 to 256 pixels.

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
- A firewall has to let in TCP 2324, TCP 2325 with TLS, and UDP 5353 for mDNS, as on Linux. Windows
  answered the first `intercom-satellite.exe` listen with two rules for that executable — one TCP and one
  UDP — and both are **Block**, so the phones cannot reach this computer until they are turned around in
  an elevated PowerShell: `Set-NetFirewallRule -DisplayName intercom-satellite -Action Allow`. A rule
  names the executable by path, so moving the deployed folder means new rules.
- Qt picks its TLS backend from what it can find: with the OpenSSL DLLs beside the executable it uses
  them (OpenSSL 3.5.10 here), and without them it falls back to Windows' Secure Channel. OpenSSL has to
  be there either way, because the app makes its own certificate with `EVP_RSA_gen` and `X509_sign`, and
  vcpkg puts those DLLs beside the executable by itself.
- Windows 11 can block camera and microphone for desktop apps under **Settings → Privacy & security
  → Camera / Microphone**; until they are allowed the app has no camera to open, and the test pattern
  is the way to try video.

## Calls against the kiosk simulator

`tools/kiosk-sim` is the kiosk for these tests. Its sound goes through PulseAudio's `pacat`, which
Windows does not have, so it logs `No playback` and sends a generated `--tone` in place of a
microphone; `--camera test` stands in for the V4L2 camera it expects. mDNS works, but its own
announcements are not the shape the app reads, so `--no-mdns` and a peer added by address is the
direct way to reach it.

```powershell
python tools\kiosk-sim\kiosk_sim.py --key test-key-1234 --port 2327 --name "Test Kiosk" `
       --tone --camera test --no-mdns --auto-answer

build\deploy\intercom-satellite.exe --verbose --no-mdns --call 192.168.1.25:2327 --video
```

The app takes its settings from `%APPDATA%\intercom-satellite\settings.conf` unless `--config` names
another file; the key and name go there, and a peer added by hand is one more line:

```ini
peers=[{"host":"192.168.1.25","port":2327,"tls":false}]
```

What worked, in this order:

| | |
|---|---|
| discovery | with mDNS on, the app found the kiosks already on this network, and another mDNS speaker found the app by name and port — with `--no-mdns`, it no longer appeared there |
| a manual peer | `--no-mdns` with the `peers` line above, and `--call 192.168.1.25:2327` |
| an outgoing call | `calling Test Kiosk`, `answers`, `answered`, `connected with Test Kiosk` |
| an outgoing video call | in 16 s: 255 frames from the kiosk, 222 to it, about 14 per second; the kiosk's `ffplay` window played what the app sent |
| an incoming call, and an announcement | `call from Test Kiosk … answered … connected`, then `announcement … plays` |
| hanging up from the kiosk | `call … ended after 12 s: Call ended` |
| starting the app twice | `Intercom Satellite is already running.` and the first window comes forward |
| TLS | with `tls=true` the identity answers over HTTPS on 2325 as well as plain HTTP on 2324 |

Sound was not heard through this test: the simulator has no PulseAudio here, so it sends a generated
tone and plays nothing, and the microphone on this computer gives the app silence (a probe reading 1.5 s
of the default input peaks at 1 out of 32767). Both audio sockets connected, which is all the test can
show. The app has no camera on this computer either — `QMediaDevices` enumerates none — so it sends its
own test pattern, which is what the kiosk displayed.

The encoder used to ask every H.264 encoder for x264's own options. OpenH264 keeps its profile in the
codec context, which that function also sets, and reads the extra string as an expression it cannot
make sense of — `[libopenh264enc] Unable to parse "profile" option value "baseline"` on every video
call. That option is asked for only when the encoder really is x264 now; the picture and the frame rate
are the same as before.

## Status here

Tested on Windows 11 with Qt 6.12.1 and MSVC 19.44: the app builds with no change to `src/`, both
tests pass (12 runs of the relay test in a row, and three full `ctest` runs), the window appears, and
Qt Multimedia reports its FFmpeg backend.

Only one change is outside the build files, in `tests/relay_test.cpp`: `dropsTheStreamsWhenNotResumed`
waited for the second tunnel to appear and then read the hello it sends, but the hello arrives a moment
after the connection is taken, so on Windows the read could still see the first tunnel's hello. It waits
for the hello now.

Still to do: firewall rules for the ports above so the phones on the network can reach this computer,
a tray entry or a Start Menu entry that starts it at logon, and an installer. Three places in `src/`
still assume Linux without breaking the build: `Discovery` reads `/proc/net/route` for the interface
that carries the default route and falls back to the first usable one, its filter for virtual
adapters knows the Linux names (`docker0`, `virbr0`) but not this machine's VirtualBox adapter, and
`QLocalServer::setSocketOptions` and `QFile::setPermissions` do nothing extra on Windows.
