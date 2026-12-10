# Downloads the parts of Qt this app needs from download.qt.io and unpacks them into one folder.
#
# The online installer at login.qt.io is the comfortable way to get Qt, and it is what
# docs/building-on-windows.md recommends for a desktop. This script is for the places where an
# installer cannot run interactively, like the build job in .github/workflows/build-windows.yml, and
# it fetches only what CMakeLists.txt asks for: qtbase, qtsvg, qttools (lupdate, lrelease),
# qttranslations, and the qtmultimedia and qtwebsockets modules.
#
#   powershell packaging\windows\fetch-qt.ps1 -Prefix D:\Qt
#   $env:QT_DIR = "D:\Qt\6.12.1\msvc2022_64"
#
# Nothing is written outside -Prefix, and a version that is already there is left alone unless -Force.

param(
    [string]$Version = "6.12.1",
    [string]$Arch = "win64_msvc2022_64",
    [string]$Prefix = "C:\Qt",
    [string[]]$Modules = @("qtmultimedia", "qtwebsockets"),
    [string[]]$Skip = @("qtdoc", "qtdeclarative", "opengl32sw"),
    [switch]$Force
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$mirror = "https://download.qt.io/online/qtsdkrepository/windows_x86/desktop"
$release = "qt6_" + ($Version.Replace(".", ""))
$installDir = Join-Path $Prefix "$Version\$Arch"

if ((Test-Path $installDir) -and !$Force) {
    Write-Host "$installDir is already there, leaving it alone. Use -Force to fetch it again."
    return
}

function Get-RemoteText([string]$url) {
    try {
        return (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 120).Content
    } catch {
        return $null
    }
}

function Save-RemoteFile([string]$url, [string]$dest) {
    try {
        Invoke-WebRequest -Uri $url -OutFile $dest -UseBasicParsing -TimeoutSec 120
        return $true
    } catch {
        return $false
    }
}

# Qt keeps its Windows archive list in one of two shapes: a newer release puts every architecture in
# a folder of its own, an older one lists them all together. The folders also drop the win64_ that
# the component names carry, so win64_msvc2022_64 is the folder msvc2022_64. Try the shapes in turn.
$folderArch = $Arch -replace '^(win64_|win32_)', ''
$repo = $null
foreach ($folder in @("$release/${release}_$folderArch", "$release/$release", "${release}_$folderArch", $release)) {
    $xml = Get-RemoteText "$mirror/$folder/Updates.xml"
    if ($xml) {
        $repo = [pscustomobject]@{ Folder = $folder; Xml = $xml }
        break
    }
}
if (!$repo) {
    throw "Could not read the Qt archive list for $Version. Check the version and architecture."
}

# One PackageUpdate block per component: a version string and the .7z files it is made of.
function Get-Component([string]$xml, [string]$component) {
    $match = [regex]::Match($xml, "<PackageUpdate>((?:(?!</PackageUpdate>).)*?<Name>$component</Name>.*?)</PackageUpdate>",
        [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if (!$match.Success) { return $null }
    $version = [regex]::Match($match.Groups[1].Value, "<Version>([^<]*)</Version>").Groups[1].Value
    $list = [regex]::Match($match.Groups[1].Value, "<DownloadableArchives>(.*?)</DownloadableArchives>",
        [System.Text.RegularExpressions.RegexOptions]::Singleline).Groups[1].Value
    $names = $list -split ",(?=.*\.7z)" | ForEach-Object { $_.Trim() } | Where-Object { $_ -like "*.7z" }
    if (!$names) { return $null }
    return [pscustomobject]@{ Version = $version; Names = $names }
}

$releaseNumber = $Version.Replace(".", "")
$wanted = @("qt.qt6.$releaseNumber.$Arch")
foreach ($module in $Modules) {
    $wanted += "qt.qt6.$releaseNumber.addons.$module.$Arch"
}

# 7-Zip unpacks the archives; the tar that ships with Windows is the fallback.
$sevenZip = (Get-Command 7z.exe, 7z -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (!$sevenZip) {
    foreach ($candidate in @("$env:ProgramFiles\7-Zip\7z.exe", "${env:ProgramFiles(x86)}\7-Zip\7z.exe")) {
        if (Test-Path $candidate) { $sevenZip = $candidate; break }
    }
}

function Expand-QtArchive([string]$file, [string]$target) {
    if ($sevenZip) {
        & $sevenZip x $file "-o$target" -y | Out-Null
    } else {
        $previous = Get-Location
        Set-Location $target
        try { tar -xf $file } finally { Set-Location $previous }
    }
    if ($LASTEXITCODE) { throw "Could not unpack $file" }
}

New-Item -ItemType Directory -Path $installDir -Force | Out-Null
$cache = Join-Path $installDir ".download"
New-Item -ItemType Directory -Path $cache -Force | Out-Null

foreach ($component in $wanted) {
    $found = Get-Component $repo.Xml $component
    if (!$found) {
        throw "$component is not in $($repo.Folder)/Updates.xml. Check the module names."
    }
    foreach ($name in $found.Names) {
        # Documentation and QML are not used by this app, and debug symbols are never shipped.
        if (($Skip + @("debug-symbols", "sources") | Where-Object { $name -like "*$_*" })) {
            Write-Host "skipping $name"
            continue
        }

        # Newer releases name the file on the server with the component version in front of the
        # name in the list, older ones use the name as it is. The checksum file says which.
        $file = $null
        foreach ($candidate in @("$($found.Version)$name", $name)) {
            if (Save-RemoteFile "$mirror/$($repo.Folder)/$component/$candidate.sha1" (Join-Path $cache "$candidate.sha1")) {
                $file = $candidate
                break
            }
        }
        if (!$file) { throw "Could not find $name under $component on download.qt.io" }

        $path = Join-Path $cache $file
        Write-Host "fetching $file"
        if (!(Test-Path $path)) {
            if (!(Save-RemoteFile "$mirror/$($repo.Folder)/$component/$file" $path)) {
                throw "Could not download $file"
            }
        }
        $expected = (Get-Content "$path.sha1" -Raw).Trim().Split(" ")[0]
        $actual = (Get-FileHash -Algorithm SHA1 -Path $path).Hash.ToLower()
        if ($expected -ne $actual) {
            Remove-Item $path -Force
            throw "$file does not match its checksum: $actual instead of $expected"
        }
        Expand-QtArchive $path $installDir
    }
}

Remove-Item $cache -Recurse -Force

if (!(Test-Path (Join-Path $installDir "bin\Qt6Core.dll"))) {
    throw "$installDir does not hold a Qt installation. The archives unpacked into an unexpected shape."
}

Write-Host ""
Write-Host "Qt $Version for $Arch is in $installDir"
Write-Host "Point the build at it with: `$env:QT_DIR = `"$installDir`""
