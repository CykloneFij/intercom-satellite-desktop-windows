# Copies the libraries the app needs next to the executable, so it starts by double-clicking it.
#
# Run after a build, from a Native Tools prompt or any shell that has QT_DIR and the build folder:
#
#   cmake --preset windows-ninja
#   cmake --build --preset windows-ninja
#   powershell packaging\windows\deploy.ps1
#
param(
    [string]$Build = "build",
    [string]$Out = "build\deploy"
)

$ErrorActionPreference = "Stop"

# Paths are relative to the folder of this script, so it works from anywhere in the repository.
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$Build = if ([System.IO.Path]::IsPathRooted($Build)) { $Build } else { Join-Path $root $Build }
$Out = if ([System.IO.Path]::IsPathRooted($Out)) { $Out } else { Join-Path $root $Out }

$exe = Join-Path $Build "intercom-satellite.exe"
if (!(Test-Path $exe)) {
    throw "No $exe. Configure and build first, with the windows-ninja preset."
}

# The Qt tools come with the Qt the build used: QT_DIR is the folder, the tools sit in its bin.
$qt = if ($env:QT_DIR) { $env:QT_DIR } else { (Get-Command windeployqt.exe -EA Stop).Source | Split-Path -Parent }
$deploy = Join-Path $qt "bin\windeployqt.exe"
if (!(Test-Path $deploy)) {
    $found = Get-ChildItem -Path $qt -Filter windeployqt.exe -Recurse -EA SilentlyContinue | Select-Object -First 1
    if (!$found) { throw "No windeployqt.exe under $qt. Set QT_DIR to the Qt folder." }
    $deploy = $found.FullName
}

$ffmpeg = Join-Path $Build "vcpkg_installed\x64-windows\bin"
if (!(Test-Path $ffmpeg)) { throw "No $ffmpeg. The FFmpeg and OpenSSL DLLs come from vcpkg." }

# A fresh folder with the program in it.
if (Test-Path $Out) { Remove-Item $Out -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Out | Out-Null
Copy-Item $exe $Out

# Qt, its plugins and the plugins the program reaches for.
& $deploy --no-translations --no-compiler-runtime (Join-Path $Out "intercom-satellite.exe")
if ($LASTEXITCODE) { throw "windeployqt failed ($LASTEXITCODE)" }

# The libraries vcpkg built. windeployqt copies Qt's own FFmpeg, which has no H.264 encoder, so
# these copies replace them: the same library versions, but with OpenH264 and the TLS library.
foreach ($name in @(
        "avcodec-63.dll", "avformat-63.dll", "avutil-61.dll", "swscale-10.dll", "swresample-7.dll",
        "openh264-8.dll", "libcrypto-3-x64.dll", "libssl-3-x64.dll"
    )) {
    $from = Join-Path $ffmpeg $name
    if (!(Test-Path $from)) { throw "No $from. Rebuild, or copy the DLL by hand." }
    Copy-Item $from $Out -Force
}

$size = (Get-ChildItem $Out -Recurse -File | Measure-Object -Property Length -Sum).Sum
"Deployed {0} files, {1:N0} MB in {2}" -f (Get-ChildItem $Out -Recurse -File).Count, ($size / 1MB), $Out
"Start it with $Out\intercom-satellite.exe"
