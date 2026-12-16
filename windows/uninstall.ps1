# Minimal uninstaller for dnsctl on Windows 11; restores prior DNS first.
$ErrorActionPreference = 'Stop'

$InstallDir = if ($env:DNSCTL_INSTALL_DIR) { $env:DNSCTL_INSTALL_DIR } else { Join-Path $env:LocalAppData 'dnsctl' }
$BinDir = Join-Path $InstallDir 'bin'
$DataDir = if ($env:DNSCTL_DATA_DIR) { $env:DNSCTL_DATA_DIR } else { Join-Path $env:ProgramData 'dnsctl' }
$ScriptPath = Join-Path $BinDir 'dnsctl.ps1'
$StateFile = Join-Path $DataDir 'state.json'

if ((Test-Path $ScriptPath) -and (Test-Path $StateFile)) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ScriptPath off | Out-Null
}

if ($env:DNSCTL_SKIP_PATH -ne '1') {
    $UserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ($UserPath) {
        $Filtered = ($UserPath -split ';' | Where-Object { $_ -ne '' -and $_ -ne $BinDir }) -join ';'
        [Environment]::SetEnvironmentVariable('Path', $Filtered, 'User')
    }
}

if (Test-Path $InstallDir) {
    Remove-Item -Path $InstallDir -Recurse -Force -ErrorAction SilentlyContinue
}
if (Test-Path $DataDir) {
    try {
        Remove-Item -Path $DataDir -Recurse -Force -ErrorAction Stop
    } catch {
        [Console]::Error.WriteLine("Warning: Could not remove $DataDir ($($_.Exception.Message)). Remove it manually from an elevated Administrator terminal.")
    }
}

Write-Output 'Uninstalled dnsctl and restored default DNS.'
