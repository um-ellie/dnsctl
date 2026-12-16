# Minimal installer for dnsctl on Windows 11.
$ErrorActionPreference = 'Stop'

$BaseUrl = if ($env:DNSCTL_BASE_URL) { $env:DNSCTL_BASE_URL.TrimEnd('/') } else { 'https://raw.githubusercontent.com/um-ellie/dnsctl/main' }
$InstallDir = if ($env:DNSCTL_INSTALL_DIR) { $env:DNSCTL_INSTALL_DIR } else { Join-Path $env:LocalAppData 'dnsctl' }
$BinDir = Join-Path $InstallDir 'bin'
$Wrappers = @{
    'dnsctl.cmd'     = ''
    'dns-on.cmd'     = 'on'
    'dns-off.cmd'    = 'off'
    'dns-set.cmd'    = 'set'
    'dns-status.cmd' = 'status'
}

New-Item -ItemType Directory -Path $BinDir -Force | Out-Null

$LocalRoot = if ($PSScriptRoot) { $PSScriptRoot } else { '' }
$IsLocal = $LocalRoot -and (Test-Path (Join-Path $LocalRoot 'bin\dnsctl.ps1'))

if ($IsLocal) {
    Copy-Item (Join-Path $LocalRoot 'bin\dnsctl.ps1') (Join-Path $BinDir 'dnsctl.ps1') -Force
    Copy-Item (Join-Path $LocalRoot 'uninstall.ps1') (Join-Path $InstallDir 'uninstall.ps1') -Force
    Copy-Item (Join-Path $LocalRoot 'wrappers\dnsctl.cmd') (Join-Path $BinDir 'dnsctl.cmd') -Force
} else {
    Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/windows/bin/dnsctl.ps1" -OutFile (Join-Path $BinDir 'dnsctl.ps1')
    Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/windows/uninstall.ps1" -OutFile (Join-Path $InstallDir 'uninstall.ps1')
    Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/windows/wrappers/dnsctl.cmd" -OutFile (Join-Path $BinDir 'dnsctl.cmd')
}

$TemplateContent = Get-Content -Path (Join-Path $BinDir 'dnsctl.cmd') -Raw
foreach ($name in $Wrappers.Keys) {
    $sub = $Wrappers[$name]
    if ($sub -ne '') {
        $content = $TemplateContent -replace 'dnsctl\.ps1" %\*', "dnsctl.ps1`" $sub %*"
        Set-Content -Path (Join-Path $BinDir $name) -Value $content -Encoding ascii -NoNewline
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
