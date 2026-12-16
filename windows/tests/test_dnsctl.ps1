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
    Assert-Eq (Test-Path (Join-Path $d4 'state.json')) $false 'dns-set when off does not activate DNS'
    $r = Invoke-DnsctlMock @('on') $d4
    Assert-Eq $r.Code 0 'dns-on exits 0'
    Assert-Eq (Test-Path (Join-Path $d4 'state.json')) $true 'state.json created on dns-on'

    $r = Invoke-DnsctlMock @('status') $d4
    Assert-Eq $r.Code 0 'dns-status exits 0'
    Assert-Eq ($r.Output -split "`n").Count 5 'dns-status outputs 5 lines'
    Assert-Eq ($r.Output -match 'Saved\s+:\s+8\.8\.8\.8 8\.8\.4\.4') $true 'dns-status displays saved servers'

    $r = Invoke-DnsctlMock @('off') $d4
    Assert-Eq $r.Code 0 'dns-off exits 0'
    Assert-Eq (Test-Path (Join-Path $d4 'state.json')) $false 'state.json removed on dns-off'

    # 5. Lookup failure triggers rollback and exits 8
    $d5 = Join-Path $TmpBase 't5'
    $r = Invoke-DnsctlMock @('on') $d5 -LookupOk $false
    Assert-Eq $r.Code 8 'dns-on lookup failure exits 8'
    Assert-Eq (Test-Path (Join-Path $d5 'state.json')) $false 'failed dns-on does not leave state.json'

    # 6. --no-verify bypasses lookup failure and presets command works
    $d6 = Join-Path $TmpBase 't6'
    $r = Invoke-DnsctlMock @('on', '--no-verify') $d6 -LookupOk $false
    Assert-Eq $r.Code 0 'dns-on --no-verify succeeds when lookup fails'
    $r = Invoke-DnsctlMock @('presets') $d6
    Assert-Eq $r.Code 0 'dnsctl presets exits 0'

    # 7. Mixed static IPv4 + DHCP IPv6 restore does not clobber IPv4
    $d7 = Join-Path $TmpBase 't7'
    $mixScript = @"
`$env:DNSCTL_DATA_DIR = '$d7'
`$env:DNSCTL_SKIP_ELEVATION = '1'
`$script:Log = @()
function Get-NetRoute { param(`$DestinationPrefix, `$ErrorAction) @([PSCustomObject]@{ ifIndex = 12; RouteMetric = 0; InterfaceMetric = 25 }) }
function Get-NetAdapter { param(`$ErrorAction) @([PSCustomObject]@{ ifIndex = 12; Name = 'Wi-Fi'; Status = 'Up'; InterfaceGuid = '{00000000-0000-0000-0000-000000000012}' }) }
function Get-ItemProperty { param(`$Path, `$Name, `$ErrorAction)
    if (`$Path -like '*\Tcpip\*') { return [PSCustomObject]@{ NameServer = '9.9.9.9' } }
    return `$null
}
function Get-DnsClientServerAddress { param(`$InterfaceIndex, `$AddressFamily, `$ErrorAction)
    return @([PSCustomObject]@{ ServerAddresses = @('9.9.9.9') })
}
function Set-DnsClientServerAddress { param(`$InterfaceIndex, `$ServerAddresses, [switch]`$ResetServerAddresses, `$ErrorAction)
    if (`$ResetServerAddresses) { `$script:Log += 'RESET' }
    else { `$script:Log += ('SET:' + (`$ServerAddresses -join ',')) }
}
function Clear-DnsClientCache { param(`$ErrorAction) }
function Resolve-DnsName { param(`$Name, [switch]`$DnsOnly, `$ErrorAction) @([PSCustomObject]@{ IPAddress = '93.184.216.34' }) }
& '$ScriptPath' on | Out-Null
`$script:Log = @()
& '$ScriptPath' off | Out-Null
Write-Output (`$script:Log -join '|')
"@
    $mixOut = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $mixScript 2>&1 | Out-String).Trim()
    Assert-Eq $mixOut 'RESET|SET:9.9.9.9' 'mixed static IPv4 + DHCP IPv6 resets first then restores 9.9.9.9'

    # 8. Installer generates wrapper shortcuts from single dnsctl.cmd
    $instDir = Join-Path $TmpBase 'inst'
    $env:DNSCTL_INSTALL_DIR = $instDir
    $env:DNSCTL_SKIP_PATH = '1'
    & (Join-Path $RepoDir 'windows\install.ps1') | Out-Null
    Assert-Eq (Test-Path (Join-Path $instDir 'bin\dns-on.cmd')) $true 'install.ps1 generates dns-on.cmd'
    Assert-Eq (Test-Path (Join-Path $instDir 'bin\dns-status.cmd')) $true 'install.ps1 generates dns-status.cmd'

    # 9. Cmd-Set config write failure rolls back adapter DNS and state.json
    $d9 = Join-Path $TmpBase 't9'
    $null = Invoke-DnsctlMock @('set', '1.1.1.1') $d9
    $null = Invoke-DnsctlMock @('on') $d9
    $cfgRollbackScript = @"
`$env:DNSCTL_DATA_DIR = '$d9'
`$env:DNSCTL_SKIP_ELEVATION = '1'
`$script:MockLog = @()
function Get-NetRoute { param(`$DestinationPrefix, `$ErrorAction) @([PSCustomObject]@{ ifIndex = 12; RouteMetric = 0; InterfaceMetric = 25 }) }
function Get-NetAdapter { param(`$ErrorAction) @([PSCustomObject]@{ ifIndex = 12; Name = 'Wi-Fi'; Status = 'Up'; InterfaceGuid = '{00000000-0000-0000-0000-000000000012}' }) }
function Get-ItemProperty { param(`$Path, `$Name, `$ErrorAction) `$null }
function Get-DnsClientServerAddress { param(`$InterfaceIndex, `$AddressFamily, `$ErrorAction) @([PSCustomObject]@{ ServerAddresses = @('192.168.1.1') }) }
function Set-DnsClientServerAddress { param(`$InterfaceIndex, `$ServerAddresses, [switch]`$ResetServerAddresses, `$ErrorAction)
    if (`$ServerAddresses) { `$script:MockLog += ('SET:' + (`$ServerAddresses -join ',')) }
}
function Clear-DnsClientCache { param(`$ErrorAction) }
function Resolve-DnsName { param(`$Name, [switch]`$DnsOnly, `$ErrorAction) @([PSCustomObject]@{ IPAddress = '93.184.216.34' }) }
. '$ScriptPath' --help | Out-Null
function Write-JsonAtomic([string]`$Path, `$Object) {
    if (`$Path -like '*config.json') { throw 'Simulated config write failure' }
    `$dir = Split-Path -Parent `$Path
    if (-not (Test-Path `$dir)) { New-Item -ItemType Directory -Path `$dir -Force | Out-Null }
    (`$Object | ConvertTo-Json -Depth 5) | Set-Content -Path `$Path -Encoding UTF8
}
try { Cmd-Set @('8.8.8.8') } catch {}
Write-Output (`$script:MockLog -join '|')
"@
    $rbOut = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $cfgRollbackScript 2>&1 | Out-String).Trim()
    Assert-Eq ($rbOut -like '*SET:8.8.8.8*SET:1.1.1.1*') $true 'Cmd-Set config write failure rolls back adapter DNS to 1.1.1.1'

    # 10. Default-route adapter change restores old adapter before applying to new one
    $d10 = Join-Path $TmpBase 't10'
    $null = Invoke-DnsctlMock @('on') $d10
    $switchScript = @"
`$env:DNSCTL_DATA_DIR = '$d10'
`$env:DNSCTL_SKIP_ELEVATION = '1'
`$script:SwitchLog = @()
function Get-NetRoute { param(`$DestinationPrefix, `$ErrorAction) @([PSCustomObject]@{ ifIndex = 24; RouteMetric = 0; InterfaceMetric = 10 }) }
function Get-NetAdapter { param(`$ErrorAction) @([PSCustomObject]@{ ifIndex = 24; Name = 'Ethernet'; Status = 'Up'; InterfaceGuid = '{00000000-0000-0000-0000-000000000024}' }) }
function Get-ItemProperty { param(`$Path, `$Name, `$ErrorAction) `$null }
function Get-DnsClientServerAddress { param(`$InterfaceIndex, `$AddressFamily, `$ErrorAction) @([PSCustomObject]@{ ServerAddresses = @('192.168.1.1') }) }
function Set-DnsClientServerAddress { param(`$InterfaceIndex, `$ServerAddresses, [switch]`$ResetServerAddresses, `$ErrorAction)
    if (`$ResetServerAddresses) { `$script:SwitchLog += "RESET:`$InterfaceIndex" }
    else { `$script:SwitchLog += "SET:`$InterfaceIndex:" + (`$ServerAddresses -join ',') }
}
function Clear-DnsClientCache { param(`$ErrorAction) }
function Resolve-DnsName { param(`$Name, [switch]`$DnsOnly, `$ErrorAction) @([PSCustomObject]@{ IPAddress = '93.184.216.34' }) }
& '$ScriptPath' on | Out-Null
Write-Output (`$script:SwitchLog -join '|')
"@
    $swOut = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $switchScript 2>&1 | Out-String).Trim()
    Assert-Eq ($swOut -like 'RESET:12*SET:24:1.1.1.1,1.0.0.1*') $true 'adapter change restores old adapter 12 before applying to 24'

    # 11. Cmd-Status performs single DNS lookup attempt when failing
    $d11 = Join-Path $TmpBase 't11'
    $statusLookupScript = @"
`$env:DNSCTL_DATA_DIR = '$d11'
`$env:DNSCTL_SKIP_ELEVATION = '1'
`$script:LookupCalls = 0
function Get-NetRoute { param(`$DestinationPrefix, `$ErrorAction) @([PSCustomObject]@{ ifIndex = 12; RouteMetric = 0; InterfaceMetric = 25 }) }
function Get-NetAdapter { param(`$ErrorAction) @([PSCustomObject]@{ ifIndex = 12; Name = 'Wi-Fi'; Status = 'Up'; InterfaceGuid = '{00000000-0000-0000-0000-000000000012}' }) }
function Get-DnsClientServerAddress { param(`$InterfaceIndex, `$AddressFamily, `$ErrorAction) @([PSCustomObject]@{ ServerAddresses = @('192.168.1.1') }) }
function Resolve-DnsName { param(`$Name, [switch]`$DnsOnly, `$ErrorAction)
    `$script:LookupCalls++
    throw 'Simulated lookup failure'
}
& '$ScriptPath' status | Out-Null
Write-Output `$script:LookupCalls
"@
    $lookupCount = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $statusLookupScript 2>&1 | Out-String).Trim()
    Assert-Eq $lookupCount '1' 'Cmd-Status makes only 1 DNS lookup attempt'

    # 12. dns-on rejects positional args
    $d12 = Join-Path $TmpBase 't12'
    $r = Invoke-DnsctlMock @('on', '9.9.9.9') $d12
    Assert-Eq $r.Code 1 'dns-on rejects positional server argument with exit 1'

    # 13. dns-status --fast skips lookup
    $r = Invoke-DnsctlMock @('status', '--fast') $d12 -LookupOk $false
    Assert-Eq $r.Code 0 'dns-status --fast exits 0'
    Assert-Eq ($r.Output -match 'Lookup\s+:\s+skipped') $true 'dns-status --fast reports Lookup : skipped'

    # 14. Failed adapter switch clears stale state.json so dns-status reports off
    $d14 = Join-Path $TmpBase 't14'
    $null = Invoke-DnsctlMock @('on') $d14
    $failSwitchScript = @"
`$env:DNSCTL_DATA_DIR = '$d14'
`$env:DNSCTL_SKIP_ELEVATION = '1'
function Get-NetRoute { param(`$DestinationPrefix, `$ErrorAction) @([PSCustomObject]@{ ifIndex = 24; RouteMetric = 0; InterfaceMetric = 10 }) }
function Get-NetAdapter { param(`$ErrorAction) @([PSCustomObject]@{ ifIndex = 24; Name = 'Ethernet'; Status = 'Up'; InterfaceGuid = '{00000000-0000-0000-0000-000000000024}' }) }
function Get-ItemProperty { param(`$Path, `$Name, `$ErrorAction) `$null }
function Get-DnsClientServerAddress { param(`$InterfaceIndex, `$AddressFamily, `$ErrorAction) @([PSCustomObject]@{ ServerAddresses = @('192.168.1.1') }) }
function Set-DnsClientServerAddress { param(`$InterfaceIndex, `$ServerAddresses, [switch]`$ResetServerAddresses, `$ErrorAction) }
function Clear-DnsClientCache { param(`$ErrorAction) }
function Resolve-DnsName { param(`$Name, [switch]`$DnsOnly, `$ErrorAction) throw 'Simulated lookup failure' }
& '$ScriptPath' on 2>`$null
exit `$LASTEXITCODE
"@
    $null = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $failSwitchScript 2>&1 | Out-String)
    Assert-Eq $LASTEXITCODE 8 'failed adapter switch exits 8'
    Assert-Eq (Test-Path (Join-Path $d14 'state.json')) $false 'failed adapter switch clears stale state.json'

    Write-Output "`nResults: $Pass passed, $Fail failed"
    if ($Fail -gt 0) { exit 1 }
} finally {
    Remove-Item -Path $TmpBase -Recurse -Force -ErrorAction SilentlyContinue
}
