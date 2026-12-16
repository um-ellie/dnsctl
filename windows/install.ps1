# Minimal installer for dnsctl on Windows 11.
$ErrorActionPreference = 'Stop'

$BaseUrl = if ($env:DNSCTL_BASE_URL) { $env:DNSCTL_BASE_URL.TrimEnd('/') } else { 'https://raw.githubusercontent.com/um-ellie/dnsctl/main' }
$InstallDir = if ($env:DNSCTL_INSTALL_DIR) { $env:DNSCTL_INSTALL_DIR } else { Join-Path $env:LocalAppData 'dnsctl' }
$BinDir = Join-Path $InstallDir 'bin'
$Wrappers = @('dnsctl.cmd', 'dns-on.cmd', 'dns-off.cmd', 'dns-set.cmd', 'dns-status.cmd')

New-Item -ItemType Directory -Path $BinDir -Force | Out-Null

$LocalRoot = if ($PSScriptRoot) { $PSScriptRoot } else { '' }
$IsLocal = $LocalRoot -and (Test-Path (Join-Path $LocalRoot 'bin\dnsctl.ps1'))

if ($IsLocal) {
    Copy-Item (Join-Path $LocalRoot 'bin\dnsctl.ps1') (Join-Path $BinDir 'dnsctl.ps1') -Force
    Copy-Item (Join-Path $LocalRoot 'uninstall.ps1') (Join-Path $InstallDir 'uninstall.ps1') -Force
    foreach ($w in $Wrappers) {
        Copy-Item (Join-Path $LocalRoot "wrappers\$w") (Join-Path $BinDir $w) -Force
    }
} else {
    Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/windows/bin/dnsctl.ps1" -OutFile (Join-Path $BinDir 'dnsctl.ps1')
    Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/windows/uninstall.ps1" -OutFile (Join-Path $InstallDir 'uninstall.ps1')
    foreach ($w in $Wrappers) {
        Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/windows/wrappers/$w" -OutFile (Join-Path $BinDir $w)
    }
}

# Add BinDir to User PATH if not already present (skip when DNSCTL_SKIP_PATH=1 for tests).
if ($env:DNSCTL_SKIP_PATH -ne '1') {
    $UserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $Entries = if ($UserPath) { $UserPath -split ';' | Where-Object { $_ -ne '' } } else { @() }
    if ($Entries -notcontains $BinDir) {
        $NewPath = (($Entries + $BinDir) -join ';')
        [Environment]::SetEnvironmentVariable('Path', $NewPath, 'User')
    }
    if (($env:Path -split ';') -notcontains $BinDir) {
        $env:Path = "$BinDir;$env:Path"
    }
}

Write-Output "Installed dnsctl to $BinDir (commands: dns-on, dns-off, dns-set, dns-status)."
Write-Output 'Open a new terminal if commands are not immediately recognized.'
