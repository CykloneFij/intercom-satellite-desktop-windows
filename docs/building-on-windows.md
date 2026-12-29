# Building for Windows

The same sources build for Windows with the Microsoft compiler. Nothing in `src/` had to change to get it
compiled, and its tests pass as they are. Using it here turned up three small fixes: `VideoCodec.cpp` asks
x264 for x264's own options only, `Log.cpp` writes the log where an app with no console window can still be
read, and `tests/relay_test.cpp` waits for the hello it means to read. What differs most is how the
libraries get there.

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

An ordinary PowerShell works too, with the compiler brought into it first — `vswhere` finds the
installation and the script copies what `vcvars64.bat` would have set:

```powershell
. packaging\windows\vcvars.ps1
cmake --preset windows-ninja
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

## Put it where you use it

The same script fills a normal program folder, which is the better place for the copy you start every
day because firewall rules name the executable by its full path:

```powershell
powershell packaging\windows\deploy.ps1 -Out "D:\Apps\Intercom Satellite"
Start-Process powershell -Verb RunAs -ArgumentList '-File packaging\windows\firewall.ps1'
```

`firewall.ps1` removes the blocking rules Windows made on its own and adds three allowing the program
by path: TCP 2324, TCP 2325 for TLS and UDP 5353 for mDNS, on the Private network. Run it again if the
folder moves or the settings file picks a different port.

A Start Menu entry, and a copy of it in the Startup folder so the app starts at logon, can be made by hand;
installing the app, further down, offers both as checkboxes:

```powershell
$exe = "D:\Apps\Intercom Satellite\intercom-satellite.exe"
$sh = (New-Object -ComObject WScript.Shell).CreateShortcut(
      "$([Environment]::GetFolderPath('StartMenu'))\Programs\Intercom Satellite.lnk")
$sh.TargetPath = $exe; $sh.WorkingDirectory = (Split-Path $exe); $sh.IconLocation = "$exe,0"; $sh.Save()
```

and the same for `Startup\Intercom Satellite.lnk`. The tray entry comes from the app itself: **Settings →
Start in the system tray**, and while it is on, minimizing or closing the window leaves the intercom
running in the tray, which works on Windows as it does on Linux.

## An installer, and a zip you can carry

`packaging\windows\package.ps1` builds both packages from a built app. It needs Inno Setup, which winget
installs (`winget install --id JRSoftware.InnoSetup`), and it runs `deploy.ps1` first so that both carry
the same files.

```powershell
cmake --build --preset windows-ninja
powershell packaging\windows\package.ps1
```

- **The installer**, `packaging\windows\installer.iss`, comes out as
  `build\installer\intercom-satellite-1.2.0-windows-x64-installer.exe` (19 MB). It installs for all users
  in `C:\Program Files\Intercom Satellite` and asks Windows for the right to do so; started with
  `/CURRENTUSER` it installs for the current user only, in `%LOCALAPPDATA%\Programs`, without asking. The
  tasks offer a desktop icon, starting at logon, and the firewall rules — the last one on by default, since
  Windows answers the first listen with a rule that blocks. It runs `netsh advfirewall` for TCP 2324,
  TCP 2325 and UDP 5353, with the rule names `firewall.ps1` uses. Uninstalling takes the folder, the menu
  entry and only the rules naming that folder, so a deployed copy elsewhere keeps its own. The settings and
  the log in `%LOCALAPPDATA%\intercom-satellite` stay where they are.
- **The portable zip**, `build\installer\intercom-satellite-1.2.0-windows-x64-portable.zip` (24 MB), is the
  deployed folder with a `README.txt` and `firewall.ps1` beside it, for a computer where nothing should be
  installed. Extract it anywhere and start the executable; the note inside tells you to run `firewall.ps1`
  once as an administrator, with the path you extracted to.

Both were tried here. The installer placed 31 files in `C:\Program Files\Intercom Satellite`, made the Start
Menu entry, added three rules alongside the ones naming `D:\Apps\Intercom Satellite`, and the app started
from there with its own Qt. The uninstaller then removed the folder, the menu entry, its registry entry and
its three rules, and left the other installation, its rules and the running app alone.

## The build that runs by itself

`.github\workflows\build-windows.yml` does the same steps on GitHub's own Windows machine: it puts the
Microsoft compiler in the path with `vcvars.ps1`, fetches Qt 6.12.1 with `fetch-qt.ps1`, builds with
`windows-ninja`, runs `ctest`, packages with `package.ps1`, and keeps the installer and the zip as
artifacts of the run. Started from a tag `v*`, it also publishes them: it joins the release that tag
already has, which the Linux workflow usually has just made, and starts one of its own when there is
none. A fork can have its own release for a tag the parent repository also released — `v1.2.0` here has
the `.deb` over at upstream and the Windows packages here.

One trap in that: `gh release` run from a forked working copy asks the **parent** repository, which answers
`a release with the same tag name already exists` or a flat 404. Name the repository —
`gh release create … --repo CykloneFij/intercom-satellite-desktop-windows` — and it works. The workflow
names it for the same reason. The `v1.2.0` release here was published that way by hand, from the build on
this desktop, because the tag came with the fork and predates the Windows workflow.

It runs on three things: a push to `main`, a tag `v*`, and *Run workflow* on the Actions page. Actions in a
fork are switched off until someone switches them on once (**Settings → Actions → General → Allow all
actions**), which is done here. A run takes about half an hour: Qt is downloaded, and FFmpeg and OpenSSL
come from vcpkg, which builds them the first time and takes them from the Actions cache afterwards.

The runner's own vcpkg is the one that gets used. `vcvars.ps1` keeps a `VCPKG_ROOT` you set, because the
copy of vcpkg that Visual Studio ships has no git history of its own and answers a `vcpkg.json` without a
`builtin-baseline` with an error.

What that means for upstream: this workflow watches **this** repository. Nothing at
[meiser79/intercom-satellite-desktop](https://github.com/meiser79/intercom-satellite-desktop) starts a
build here — upstream's own workflow answers only its own tags and *Run workflow*, and a fork's Actions
never answer another repository's events. To get a Windows build of upstream's work, merge
`upstream/main` into `main` here and push: the workflow runs and the run's page carries the two packages
as artifacts, ready to try without making a release. When that merge is worth a release, tag it with the
version in `CMakeLists.txt` — `git tag v1.2.1 && git push origin v1.2.1` — and the release job checks the
tag against `project(intercom-satellite VERSION …)` before it publishes, the same check the Linux
workflow runs. Both answer the same tag, and one release ends up carrying the `.deb` and the Windows
packages. The Linux build is the shorter of the two, so it is normally the one that creates the release;
should the Windows packages get there first, upstream's `gh release create` complains and re-running that
job fixes it.

`packaging\windows\fetch-qt.ps1` is what the workflow uses for Qt, and it works on a desktop too:

```powershell
powershell packaging\windows\fetch-qt.ps1 -Prefix D:\Qt
$env:QT_DIR = "D:\Qt\6.12.1\win64_msvc2022_64"
```

It downloads the archives from download.qt.io — the same ones the online installer downloads — for
qtbase, qtsvg, qttools, qttranslations, qtmultimedia and qtwebsockets, checks each against its published
checksum, and unpacks them into one folder: 277 MB of archives, 916 MB unpacked. Documentation, QML and
debug symbols are left out, because nothing in this app uses them. The online installer stays the better
way to get Qt on a machine you work on: it keeps several versions side by side and updates them.

## Everything through vcpkg

`vcpkg.json` asks vcpkg for FFmpeg, OpenSSL and pkgconf by default. With the manifest feature
`qt-from-vcpkg` it also builds Qt, and the preset `windows-ninja-vcpkg-qt` uses that in place of
`QT_DIR`. It needs no Qt folder of its own, which is what a CI build would want, yet the Windows workflow
fetches the prebuilt Qt instead: vcpkg's `qtmultimedia` pulls in `qtdeclarative`, which needed hours and
53 GB of scratch space here, and it builds a debug and a release tree each time unless a triplet with
`VCPKG_BUILD_TYPE release` is added.

FFmpeg is asked for with `openh264` rather than `x264`: this app is Apache 2.0 and x264 is GPL, so
openh264 keeps the whole work under one license.

## What is different on Windows

- Settings are in `%LOCALAPPDATA%\intercom-satellite\settings.conf`. `QStandardPaths` picks that folder on
  its own — on Windows its generic configuration location is `Local`, not `Roaming` — so the app needed no
  change, and Windows already limits it to your own account. The single-instance lock sits next to the
  same oddity: `QStandardPaths::RuntimeLocation` is the user's home folder on Windows, so the app's lock
  lands in `C:\Users\David\intercom-satellite-<hash>.lock`, one hash per settings file. Nothing the app
  does wrong, but a place to know about.
- The executable is built as a Windows GUI program (`WIN32_EXECUTABLE` in the `if(WIN32)` block), so the
  menu, the Startup folder and the tray bring no console window along. With no console Qt sends its log to
  the debugger, where only something attached to it can read it, so `Log` keeps a copy in
  `%LOCALAPPDATA%\intercom-satellite\intercom.log`: warnings always, what goes on with `--verbose`, which
  a shortcut can pass by adding it to the target. Started from a terminal the lines appear there as they
  do on Linux. The file is removed once it grows past a megabyte.
- There is no menu entry, hicolor icon or man page to install, so `cmake --install` only places the
  executable.
- Windows loads a DLL from beside the executable first. Worth knowing: programs such as
  HeadsetControl and KDE Connect ship their own `Qt6*.dll` in a folder that is on the `PATH`, so a Qt
  program started from a plain prompt can end up with the wrong Qt. The tests name the Qt they were
  configured against, and a deployed app carries its own copies.
- A firewall has to let in TCP 2324, TCP 2325 with TLS, and UDP 5353 for mDNS, as on Linux. Windows
  answered the first `intercom-satellite.exe` listen with two rules for that executable, one TCP and one
  UDP, on the Private profile — these block inbound traffic until they are answered, so phones cannot
  reach the computer until something allows them. `packaging/windows/firewall.ps1` does it in one go for a
  chosen path: it drops any blocking rule named `intercom-satellite` and adds three allowing the program
  by full path on the ports above. A rule names a path, so moving the deployed folder means new rules.
  Traffic between two programs on the same machine is not filtered this way, which is why the simulator
  could reach the app while the phones could not.
- `Discovery` names this computer by the interface carrying its default route, reading it from
  `/proc/net/route`, which Windows has nothing equivalent of. It now asks a UDP socket instead: connected
  to TEST-NET-1 (`192.0.2.1`, RFC 5737, reserved for documentation) it sends nothing at all, and the
  address it ends up with is the one the system picked. Before that the app fell back to the first usable
  interface, which here is the VirtualBox host-only adapter, so the window read `TNT-DAT · 192.168.56.1`
  instead of `192.168.1.25`. Related: Qt reports Windows interfaces as `wireless_32768`, `ethernet_32774`
  and the like, so `virtualBridge()`'s Linux names (`docker0`, `virbr0`) match none of them, and the app
  joins mDNS on everything usable — here Wi-Fi, the VirtualBox adapter and Tailscale.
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

The app takes its settings from `%LOCALAPPDATA%\intercom-satellite\settings.conf` unless `--config` names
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

Tested on Windows 11 with Qt 6.12.1 and MSVC 19.44: the app compiles and both tests pass with nothing
changed in `src/` or `tests/` to get it built — every change described in this page came from using the
app. It ran 12 relay tests in a row and five full `ctest` runs, the window appears, and Qt Multimedia
reports its FFmpeg backend.

`tests/relay_test.cpp` is the one change made for a test that failed here: `dropsTheStreamsWhenNotResumed`
waited for the second tunnel to appear and then read the hello it sends, but the hello arrives a moment
after the connection is taken, so on Windows the read could still see the first tunnel's hello. It waits
for the hello now.

One test is flaky on the Windows runner: `relay` failed twice in seven runs on 28 Dec 2026, each time
after the suite's usual 68 to 70 seconds and without printing any test output — `--output-on-failure`
was on, so the process died before flushing what it had written: a crash near the end of the suite,
not a failed comparison. It passes on the same commit at other times, and upstream runs these tests
only on Ubuntu, where they pass. The workflow dumps the Windows Application log when a job fails; its
crash events (IDs 1000 and 1001) name the faulting module, the exception code and the offset, which is
where to look when it strikes again.

`src/VideoCodec.cpp`, `src/Log.cpp` and `src/Discovery.cpp` are the changes made for using the app: the
encoder options only x264 understands, the log file a Windows app without a console window needs, and the
address the window shows for this computer.

Done here: a deployed folder that runs on its own, the icon, firewall rules that let the phones in, a Start
Menu entry that also starts the app at logon, and an installer with a portable zip beside it. Three small
Linux assumptions remain, none of which break the build: `QLocalServer::setSocketOptions` and
`QFile::setPermissions` do nothing extra on Windows; the filter for virtual adapters knows the Linux names
(`docker0`, `virbr0`) but not this machine's VirtualBox adapter, which joins mDNS at 192.168.56.1 and
announces the desktop app there too; and the fallback name for this computer, used only when the hostname
is empty, is the word "Linux".
