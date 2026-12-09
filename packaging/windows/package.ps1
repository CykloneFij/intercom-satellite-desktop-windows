# Builds the two Windows packages from a built app: an installer and a portable zip.
#
#   cmake --preset windows-ninja
#   cmake --build --preset windows-ninja
#   powershell packaging\windows\package.ps1
#
# Needs Qt (QT_DIR), the vcpkg libraries of that build, and Inno Setup:
#
#   winget install --id JRSoftware.InnoSetup
#
# The installer asks Windows for the right to install for all users, offers a Start Menu entry, starting
# at logon and the firewall rules, and puts the app in C:\Program Files. The zip is the same files with
# nothing to install: extract it anywhere and start the executable, then run the firewall script from it
# once as an administrator.
#
#   powershell packaging\windows\package.ps1 -Out "D:\release"

param(
    [string]$Build = "build",
    [string]$Out = "build\installer",
    [string]$InnoSetup = ""
)

$ErrorActionPreference = "Stop"

# Paths are relative to the folder of this script, so it works from anywhere in the repository.
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$Build = if ([System.IO.Path]::IsPathRooted($Build)) { $Build } else { Join-Path $root $Build }
$Out = if ([System.IO.Path]::IsPathRooted($Out)) { $Out } else { Join-Path $root $Out }

$version = Select-String -Path (Join-Path $root "CMakeLists.txt") -Pattern 'project\(intercom-satellite VERSION ([0-9.]+)' |
    Select-Object -First 1
if (!$version) { throw "No version in CMakeLists.txt." }
$version = $version.Matches[0].Groups[1].Value

$iscc = $InnoSetup
if (!$iscc) {
    $found = @((Get-Command ISCC.exe -EA SilentlyContinue).Source) + @(
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe"
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if (!$found) { throw "No ISCC.exe. Install Inno Setup: winget install --id JRSoftware.InnoSetup" }
    $iscc = $found
}

if (Test-Path $Out) { Remove-Item $Out -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Out | Out-Null

# Everything the app needs to run on its own, in a folder of its own.
$staging = Join-Path $Out "staging"
& (Join-Path $PSScriptRoot "deploy.ps1") -Build $Build -Out $staging | ForEach-Object { Write-Host $_ }

& $iscc "/DSourceDir=$staging" "/DAppVersion=$version" "/DOutputDir=$Out" `
    (Join-Path $PSScriptRoot "installer.iss") | Select-Object -Last 3
if ($LASTEXITCODE) { throw "ISCC failed ($LASTEXITCODE)" }

# The portable zip: the same files, a note, and the firewall script for whoever extracts it.
$portable = Join-Path $Out "portable"
New-Item -ItemType Directory -Force -Path $portable | Out-Null
Copy-Item -Path $staging -Destination (Join-Path $portable "intercom-satellite") -Recurse
Copy-Item (Join-Path $PSScriptRoot "firewall.ps1") (Join-Path $portable "intercom-satellite")

Set-Content -Path (Join-Path $portable "intercom-satellite\README.txt") -Encoding UTF8 -Value @"
Intercom Satellite $version for Windows, 64 bit

Copy this folder wherever you like and start intercom-satellite.exe. It carries the Qt, FFmpeg and
OpenSSL libraries it needs, so there is nothing to install. Settings and the log go to
%LOCALAPPDATA%\intercom-satellite.

Kiosks and phones reach this computer through Windows Firewall, which answers the first listen with a
rule that blocks. Run this once from a PowerShell started as an administrator, with the path you
extracted the folder to:

    powershell -File firewall.ps1 -Exe "D:\Apps\Intercom Satellite\intercom-satellite.exe"

It allows TCP 2324 for calls, TCP 2325 when TLS is on and UDP 5353 for mDNS, on the Private profile.
The rules name the executable by its full path, so run it again if the folder moves.
"@

$zip = Join-Path $Out "intercom-satellite-$version-windows-x64-portable.zip"
Compress-Archive -Path (Join-Path $portable "intercom-satellite") -DestinationPath $zip
Remove-Item $portable -Recurse -Force

foreach ($file in @("intercom-satellite-$version-windows-x64-installer.exe",
                    "intercom-satellite-$version-windows-x64-portable.zip")) {
    $p = Join-Path $Out $file
    "{0}  {1:N0} MB" -f $p, ((Get-Item $p).Length / 1MB)
}
