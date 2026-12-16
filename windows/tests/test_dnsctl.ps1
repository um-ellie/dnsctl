# Isolated mock test suite for dnsctl on Windows 11 (never touches real host adapters).
$ErrorActionPreference = 'Stop'

$RepoDir = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$ScriptPath = Join-Path $RepoDir 'windows\bin\dnsctl.ps1'

$Pass = 0
$Fail = 0

function Assert-Eq($Got, $Want, [string]$Label) {
    if ($Got -eq $Want) {
        Write-Output "PASS: $Label"
        $script:Pass++
    } else {
        [Console]::Error.WriteLine("FAIL: $Label (got '$Got', want '$Want')")
        $script:Fail++
    }
}

$TmpBase = Join-Path $env:TEMP ("dnsctl-test-" + [System.Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $TmpBase -Force | Out-Null

try {
    $env:DNSCTL_SKIP_ELEVATION = '1'

    # Mock state for NetTCPIP / DnsClient cmdlets inside a child PowerShell run
    function Invoke-DnsctlMock([string[]]$CliArgs, [string]$DataDir, [bool]$LookupOk = $true, [string]$PriorMode = 'dhcp') {
        $mock = @"
`$env:DNSCTL_DATA_DIR = '$DataDir'
`$env:DNSCTL_SKIP_ELEVATION = '1'
`$script:MockApplied = @()
`$script:MockResetCalled = `$false

function Get-NetRoute { param(`$DestinationPrefix, `$ErrorAction) @([PSCustomObject]@{ ifIndex = 12; RouteMetric = 0; InterfaceMetric = 25 }) }
function Get-NetAdapter { param(`$ErrorAction) @([PSCustomObject]@{ ifIndex = 12; Name = 'Wi-Fi'; Status = 'Up'; InterfaceGuid = '{00000000-0000-0000-0000-000000000012}' }) }
function Get-ItemProperty { param(`$Path, `$Name, `$ErrorAction)
    if ('$PriorMode' -eq 'static') { return [PSCustomObject]@{ NameServer = '9.9.9.9' } }
    return `$null
}
function Get-DnsClientServerAddress { param(`$InterfaceIndex, `$AddressFamily, `$ErrorAction)
    if ('$PriorMode' -eq 'static') { return [PSCustomObject]@{ ServerAddresses = @('9.9.9.9') } }
    return [PSCustomObject]@{ ServerAddresses = @('192.168.1.1') }
}
function Set-DnsClientServerAddress { param(`$InterfaceIndex, `$ServerAddresses, [switch]`$ResetServerAddresses, `$ErrorAction)
    if (`$ResetServerAddresses) { `$script:MockResetCalled = `$true }
    else { `$script:MockApplied = `$ServerAddresses }
}
function Clear-DnsClientCache { param(`$ErrorAction) }
function Resolve-DnsName { param(`$Name, [switch]`$DnsOnly, `$ErrorAction)
    if (`$$LookupOk) { return @([PSCustomObject]@{ IPAddress = '93.184.216.34' }) }
    throw 'Simulated lookup failure'
}
& '$ScriptPath' $(($CliArgs | ForEach-Object { "'$_'" }) -join ' ')
exit `$LASTEXITCODE
"@
        $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $mock 2>&1 | Out-String
        return @{ Output = $out.Trim(); Code = $LASTEXITCODE }
    }

    # 1. Help output
    $r = Invoke-DnsctlMock @('--help') (Join-Path $TmpBase 't1')
    Assert-Eq $r.Code 0 'dnsctl --help exits 0'

    # 2. Invalid IP rejected with exit 4
    $r = Invoke-DnsctlMock @('set', '256.1.1.1') (Join-Path $TmpBase 't2')
    Assert-Eq $r.Code 4 'dns-set rejects invalid IP 256.1.1.1 with exit 4'

    $r = Invoke-DnsctlMock @('set', '01.1.1.1') (Join-Path $TmpBase 't2b')
    Assert-Eq $r.Code 4 'dns-set rejects leading-zero IP 01.1.1.1 with exit 4'

    # 3. Missing args rejected with exit 5
    $r = Invoke-DnsctlMock @('set') (Join-Path $TmpBase 't3')
    Assert-Eq $r.Code 5 'dns-set with no args exits 5'

    # 4. Valid set + on + status + off lifecycle
    $d4 = Join-Path $TmpBase 't4'
    $r = Invoke-DnsctlMock @('set', 'google') $d4
    Assert-Eq $r.Code 0 'dns-set google exits 0'
    $r = Invoke-DnsctlMock @('on') $d4
    Assert-Eq $r.Code 0 'dns-on exits 0'
    Assert-Eq (Test-Path (Join-Path $d4 'state.json')) $true 'state.json created on dns-on'

    $r = Invoke-DnsctlMock @('status') $d4
    Assert-Eq $r.Code 0 'dns-status exits 0'
    Assert-Eq ($r.Output -split "`n").Count 4 'dns-status outputs 4 lines'

    $r = Invoke-DnsctlMock @('off') $d4
    Assert-Eq $r.Code 0 'dns-off exits 0'
    Assert-Eq (Test-Path (Join-Path $d4 'state.json')) $false 'state.json removed on dns-off'

    # 5. Lookup failure triggers rollback and exits 8
    $d5 = Join-Path $TmpBase 't5'
    $r = Invoke-DnsctlMock @('on') $d5 -LookupOk $false
    Assert-Eq $r.Code 8 'dns-on lookup failure exits 8'
    Assert-Eq (Test-Path (Join-Path $d5 'state.json')) $false 'failed dns-on does not leave state.json'

    Write-Output "`nResults: $Pass passed, $Fail failed"
    if ($Fail -gt 0) { exit 1 }
} finally {
    Remove-Item -Path $TmpBase -Recurse -Force -ErrorAction SilentlyContinue
}
