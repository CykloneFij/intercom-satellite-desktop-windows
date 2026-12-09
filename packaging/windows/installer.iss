; The Windows installer, built by packaging\windows\package.ps1. That script deploys the app with its
; libraries into a staging folder first and passes that folder, the version from CMakeLists.txt and the
; output folder in, all of them as full paths because relative ones are looked for next to this script:
;
;   ISCC.exe /DSourceDir=D:\GIT\intercom-satellite-desktop-windows\build\installer\staging ^
;            /DAppVersion=1.2.0 /DOutputDir=D:\GIT\intercom-satellite-desktop-windows\build\installer ^
;            packaging\windows\installer.iss
;
; It installs for all users and asks Windows for the right to do so. Started with /CURRENTUSER it
; installs for the current user only, without asking, into %LOCALAPPDATA%\Programs.

#pragma checkups

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #error Give SourceDir: run packaging\windows\package.ps1
#endif
#ifndef OutputDir
  #define OutputDir "build\installer"
#endif

#define AppName "Intercom Satellite"
#define AppExe "intercom-satellite.exe"

[Setup]
; A stable id, so a new version replaces this installation instead of standing beside it.
AppId={{01A25C77-53C0-742B-ADC6-080AA800089A}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=Peter Meiser
AppPublisherURL=https://github.com/meiser79/intercom-satellite-desktop
AppSupportURL=https://github.com/meiser79/intercom-satellite-desktop/issues
AppCopyright=Copyright 2026 Peter Meiser
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
LicenseFile=..\..\LICENSE
OutputDir={#OutputDir}
OutputBaseFilename=intercom-satellite-{#AppVersion}-windows-x64-installer
SetupIconFile=intercom-satellite.ico
UninstallDisplayName={#AppName}
VersionInfoVersion={#AppVersion}
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
PrivilegesRequiredOverridesAllowed=dialog commandline
MinVersion=10.0
SolidCompression=yes
Compression=lzma2/max
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "german"; MessagesFile: "compiler:Languages\German.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked
Name: "startup"; Description: "Start {#AppName} when I sign in"; GroupDescription: "When to start:"; Flags: unchecked
Name: "firewall"; Description: "Let the kiosks through Windows Firewall"; GroupDescription: "On the local network:"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon
; The app itself has no autostart to speak of: Windows starts whatever sits in the Startup folder.
Name: "{autostartup}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: startup

[Run]
; The kiosks and phones have to reach this computer: 2324, the TLS port 2325, and 5353 for mDNS. Windows
; answers the first listen with a rule that blocks, so allowing them here saves the user from answering a
; popup mid-call. The rule names are the ones packaging\windows\firewall.ps1 uses, which points them at a
; folder of your choosing instead.
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Intercom Satellite call"" dir=in action=allow protocol=TCP localport=2324 program=""{app}\{#AppExe}"" profile=private"; Flags: runhidden; Tasks: firewall
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Intercom Satellite call over TLS"" dir=in action=allow protocol=TCP localport=2325 program=""{app}\{#AppExe}"" profile=private"; Flags: runhidden; Tasks: firewall
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Intercom Satellite mDNS"" dir=in action=allow protocol=UDP localport=5353 program=""{app}\{#AppExe}"" profile=private"; Flags: runhidden; Tasks: firewall
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#StringChange(AppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
; Only the rules naming this folder, so another installation on the same computer keeps its own.
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Intercom Satellite call"" program=""{app}\{#AppExe}"""; Flags: runhidden; RunOnceId: "dropCall"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Intercom Satellite call over TLS"" program=""{app}\{#AppExe}"""; Flags: runhidden; RunOnceId: "dropTls"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Intercom Satellite mDNS"" program=""{app}\{#AppExe}"""; Flags: runhidden; RunOnceId: "dropMdns"
