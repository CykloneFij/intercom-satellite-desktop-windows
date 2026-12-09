# Lets the phones on the network reach this computer. Windows answers the first listen by a program
# with a rule that blocks, so the rules below replace those.
#
# Run it once as an administrator, after deploying:
#
#   powershell packaging\windows\deploy.ps1 -Out "D:\Apps\Intercom Satellite"
#   Start-Process powershell -Verb RunAs -ArgumentList '-File packaging\windows\firewall.ps1'
#
# The rules name the executable by its full path, so run this again if the deployed folder moves. Rules
# naming another copy on this computer - an installed one, say - are left alone. The ports are the ones the
# app listens on: 2324, the TLS port 2325 when TLS is on, and 5353 for mDNS. If the settings file picks
# another port, the rules have to name that one too.
param(
    [string]$Exe = "D:\Apps\Intercom Satellite\intercom-satellite.exe",
    [string]$Log = ""
)

$ErrorActionPreference = "Stop"

function Report($line) {
    Write-Host $line
    if ($Log) { Add-Content $Log $line }
}

if (!(Test-Path $Exe)) { throw "No $Exe. Deploy first, or pass -Exe." }

# The two rules Windows made when the program first listened: a TCP one and a UDP one, both Block, and
# usually pointing at a copy in a build folder that may not exist any more.
Get-NetFirewallRule -DisplayName "intercom-satellite" -EA SilentlyContinue |
    Where-Object { $_.Action -eq "Block" } |
    ForEach-Object {
        $program = ($_ | Get-NetFirewallApplicationFilter).Program
        Remove-NetFirewallRule -Name $_.Name
        Report "removed the block rule Windows made for $program"
    }

foreach ($rule in @(
        @{ Name = "Intercom Satellite call"; Port = "2324"; Protocol = "TCP" },
        @{ Name = "Intercom Satellite call over TLS"; Port = "2325"; Protocol = "TCP" },
        @{ Name = "Intercom Satellite mDNS"; Port = "5353"; Protocol = "UDP" }
    )) {
    # This executable, and any rule pointing at a program that is not there any more. Rules naming another
    # installation are left alone: an installed copy and a deployed one can both be on this computer.
    Get-NetFirewallRule -DisplayName $rule.Name -EA SilentlyContinue | ForEach-Object {
        $program = ($_ | Get-NetFirewallApplicationFilter).Program
        if ($program -eq $Exe -or !(Test-Path $program)) { Remove-NetFirewallRule -Name $_.Name }
    }
    New-NetFirewallRule -DisplayName $rule.Name -Direction Inbound -Action Allow -Program $Exe `
        -Protocol $rule.Protocol -LocalPort $rule.Port -Profile Private -Enabled True | Out-Null
    Report "allowed $($rule.Protocol) port $($rule.Port) for $Exe"
}

Report "rules now:"
Get-NetFirewallRule -DisplayName "Intercom Satellite*" -EA SilentlyContinue |
    ForEach-Object { Report "  $($_.DisplayName): $($_.Enabled), $($_.Direction), $($_.Action)" }
