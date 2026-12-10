# Brings the Microsoft compiler into the shell you run it from, so the build works from an ordinary
# PowerShell instead of a "Developer Command Prompt".
#
# Run it as a dot-command, because it sets variables in the current shell:
#
#   . packaging\windows\vcvars.ps1
#   cmake --preset windows-ninja
#
# It finds the Visual Studio or Build Tools installation with vswhere, which is in a fixed place on
# every Windows machine that has one, and then copies the environment vcvars64.bat would set.
# The build needs vcpkg as well: set VCPKG_ROOT to your vcpkg folder, or let the preset find it.

$ErrorActionPreference = "Stop"

$vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
if (!(Test-Path $vswhere)) {
    throw "No $vswhere. Install Visual Studio or the Build Tools, with the Desktop development with C++ workload."
}

$installation = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
    -property installationPath
if (!$installation) {
    throw "Visual Studio is installed, but none of them has the C++ tools (Microsoft.VisualStudio.Component.VC.Tools.x86.x64)."
}

$vcvars = Join-Path $installation "VC\Auxiliary\Build\vcvars64.bat"
if (!(Test-Path $vcvars)) { throw "No $vcvars" }

foreach ($line in & cmd /c "`"$vcvars`" && set") {
    $name, $value = $line -split "=", 2
    if ($name -and $null -ne $value) { Set-Item -Path "Env:$name" -Value $value }
}

Write-Host "Using the C++ tools of $installation"
if (!$env:VCPKG_ROOT) {
    Write-Host "VCPKG_ROOT is not set. Set it to your vcpkg folder, for example: `$env:VCPKG_ROOT = 'D:\GIT\tools\vcpkg'"
}
