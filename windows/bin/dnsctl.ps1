# dnsctl.ps1 - minimal, safe system-wide DNS switcher for Windows 11.
# Supports active default-route adapter with exact DHCP/Static rollback and Mutex locking.
$ErrorActionPreference = 'Stop'

$DataDir = if ($env:DNSCTL_DATA_DIR) { $env:DNSCTL_DATA_DIR } else { Join-Path $env:ProgramData 'dnsctl' }
$ConfigFile = Join-Path $DataDir 'config.json'
$StateFile = Join-Path $DataDir 'state.json'
$TestDomain = if ($env:DNSCTL_TEST_DOMAIN) { $env:DNSCTL_TEST_DOMAIN } else { 'example.com' }
$ManagerName = 'Windows-DnsClient'
$script:NoVerify = $false

$EXIT_USAGE = 1
$EXIT_NOADMIN = 2
$EXIT_NOMGR = 3
$EXIT_INVALID = 4
$EXIT_NOARGS = 5
$EXIT_LOCKED = 6
$EXIT_BACKEND = 7
$EXIT_LOOKUP = 8
$EXIT_ABORT = 10

$PresetOrder = @('cloudflare', 'google', 'quad9')
$Presets = @{
    'cloudflare' = @('1.1.1.1', '1.0.0.1')
    'google'     = @('8.8.8.8', '8.8.4.4')
    'quad9'      = @('9.9.9.9', '149.112.112.112')
}

function Fail([string]$Message, [int]$Code = 1) {
    [Console]::Error.WriteLine("Error: $Message")
    exit $Code
}

function Test-ValidIPv4([string]$Ip) {
    if ([string]::IsNullOrWhiteSpace($Ip)) { return $false }
    if ($Ip -notmatch '^(0|[1-9][0-9]{0,2})(\.(0|[1-9][0-9]{0,2})){3}$') { return $false }
    $parsed = $null
    return ([System.Net.IPAddress]::TryParse($Ip, [ref]$parsed) -and
        $parsed.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork)
}

function Test-ValidIPv6([string]$Ip) {
    if ([string]::IsNullOrWhiteSpace($Ip) -or $Ip -eq '::' -or $Ip -match ':::' -or $Ip -notmatch '^[0-9a-fA-F:]+$') { return $false }
    $parsed = $null
    return ([System.Net.IPAddress]::TryParse($Ip, [ref]$parsed) -and
        $parsed.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6)
}

function Test-ValidServers([string[]]$Servers) {
    if (-not $Servers -or $Servers.Count -eq 0) { return $false }
    foreach ($s in $Servers) {
        if (-not ((Test-ValidIPv4 $s) -or (Test-ValidIPv6 $s))) { return $false }
    }
    return $true
}

function Write-JsonAtomic([string]$Path, $Object) {
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $tmp = "$Path.tmp.$([System.Guid]::NewGuid().ToString('N'))"
    try {
        ($Object | ConvertTo-Json -Depth 5) | Set-Content -Path $tmp -Encoding UTF8
        Move-Item -Path $tmp -Destination $Path -Force
    } catch {
        if (Test-Path $tmp) { Remove-Item -Path $tmp -Force -ErrorAction SilentlyContinue }
        throw
    }
}

function Read-SavedServers {
    if (-not (Test-Path $ConfigFile)) { return @() }
    try {
        $raw = Get-Content -Path $ConfigFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $list = @($raw.servers | Where-Object { $_ -is [string] -and $_.Trim() -ne '' })
        if ($list.Count -gt 0 -and (Test-ValidServers $list)) { return $list }
    } catch {}
    return @()
}

function Read-State {
    if (-not (Test-Path $StateFile)) { return $null }
    try {
        $st = Get-Content -Path $StateFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($st.active -eq $true -and $null -ne $st.interface_index) { return $st }
    } catch {}
    return $null
}

function Get-ActiveAdapter {
    $routes = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue)
    if ($routes.Count -eq 0) {
        $routes = @(Get-NetRoute -DestinationPrefix '::/0' -ErrorAction SilentlyContinue)
    }
    $upAdapters = @{}
    foreach ($a in @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })) {
        $upAdapters[$a.ifIndex] = $a
    }
    $best = $routes |
        Where-Object { $upAdapters.ContainsKey($_.ifIndex) } |
        Sort-Object { $_.RouteMetric + $_.InterfaceMetric } |
        Select-Object -First 1
    if (-not $best) { return $null }
    return $upAdapters[$best.ifIndex]
}

function Get-AdapterDnsSnapshot([int]$InterfaceIndex, [string]$InterfaceGuid) {
    $snap = @{}
    foreach ($family in @('IPv4', 'IPv6')) {
        $regSub = if ($family -eq 'IPv4') { 'Tcpip' } else { 'Tcpip6' }
        $regPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$regSub\Parameters\Interfaces\$InterfaceGuid"
        $mode = 'dhcp'
        $servers = @()
        try {
            $ns = (Get-ItemProperty -Path $regPath -Name 'NameServer' -ErrorAction SilentlyContinue).NameServer
            if (-not [string]::IsNullOrWhiteSpace($ns)) {
                $mode = 'static'
                $servers = @($ns -split '[, ]+' | Where-Object { $_ -ne '' })
            }
        } catch {}
        if ($mode -eq 'static' -and $servers.Count -eq 0) {
            $cur = Get-DnsClientServerAddress -InterfaceIndex $InterfaceIndex -AddressFamily $family -ErrorAction SilentlyContinue
            if ($cur -and $cur.ServerAddresses) { $servers = @($cur.ServerAddresses) }
        }
        $snap[$family] = @{ mode = $mode; servers = $servers }
    }
    return $snap
}

function Set-AdapterDnsState {
    param(
        [int]$InterfaceIndex,
        [string[]]$Servers,
        $PriorIpv4 = $null,
        $PriorIpv6 = $null
    )
    $needReset = $false
    $targetServers = @()
    if ($PSBoundParameters.ContainsKey('Servers')) {
        $v4 = @($Servers | Where-Object { Test-ValidIPv4 $_ })
        $v6 = @($Servers | Where-Object { Test-ValidIPv6 $_ })
        if ($v4.Count -eq 0 -and $v6.Count -eq 0) { throw 'No valid IPv4 or IPv6 servers provided.' }
        $needReset = ($v4.Count -eq 0 -or $v6.Count -eq 0)
        $targetServers = if ($v4.Count -gt 0 -and $v6.Count -gt 0) { $Servers } elseif ($v4.Count -gt 0) { $v4 } else { $v6 }
    } else {
        $v4Static = ($null -ne $PriorIpv4 -and $PriorIpv4.mode -eq 'static' -and $PriorIpv4.servers -and @($PriorIpv4.servers).Count -gt 0)
        $v6Static = ($null -ne $PriorIpv6 -and $PriorIpv6.mode -eq 'static' -and $PriorIpv6.servers -and @($PriorIpv6.servers).Count -gt 0)
        $needReset = (-not $v4Static -or -not $v6Static)
        if ($v4Static) { $targetServers += @($PriorIpv4.servers) }
        if ($v6Static) { $targetServers += @($PriorIpv6.servers) }
    }

    if ($needReset) {
        Set-DnsClientServerAddress -InterfaceIndex $InterfaceIndex -ResetServerAddresses -ErrorAction Stop
    }
    if ($targetServers.Count -gt 0) {
        Set-DnsClientServerAddress -InterfaceIndex $InterfaceIndex -ServerAddresses $targetServers -ErrorAction Stop
    }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
}

function Test-DnsLookup([int]$Attempts = 3, [int]$TimeoutMs = 0) {
    if ($script:NoVerify) { return $true }
    $delays = @(200, 500)
    $isMocked = ((Get-Command Resolve-DnsName -ErrorAction SilentlyContinue).CommandType -eq 'Function')
    for ($attempt = 1; $attempt -le $Attempts; $attempt++) {
        try {
            if ($TimeoutMs -gt 0 -and -not $isMocked) {
                $task = [System.Net.Dns]::GetHostAddressesAsync($TestDomain)
                if ($task.Wait($TimeoutMs) -and $task.Result.Count -gt 0) { return $true }
            } else {
                $res = Resolve-DnsName -Name $TestDomain -DnsOnly -ErrorAction Stop
                if ($res) { return $true }
            }
        } catch {}
        if ($attempt -lt $Attempts) { Start-Sleep -Milliseconds $delays[$attempt - 1] }
    }
    return $false
}

function Invoke-ApplyAndVerify([string[]]$Servers) {
    $adapter = Get-ActiveAdapter
    if (-not $adapter) { Fail 'No active network adapter with a default route found.' $EXIT_NOMGR }

    $prevState = Read-State
    $hadState = ($null -ne $prevState)
    $adapterChanged = ($hadState -and ([int]$prevState.interface_index -ne [int]$adapter.ifIndex))
    $targetIdx = [int]$adapter.ifIndex
    $targetAlias = [string]$adapter.Name

    if ($adapterChanged) {
        try {
            Set-AdapterDnsState -InterfaceIndex ([int]$prevState.interface_index) -PriorIpv4 $prevState.prior_ipv4 -PriorIpv6 $prevState.prior_ipv6
        } catch {}
    }

    if ($hadState -and -not $adapterChanged) {
        $priorV4 = $prevState.prior_ipv4
        $priorV6 = $prevState.prior_ipv6
        $prevApplied = @($prevState.applied_servers)
    } else {
        $snap = Get-AdapterDnsSnapshot -InterfaceIndex $targetIdx -InterfaceGuid $adapter.InterfaceGuid
        $priorV4 = $snap['IPv4']
        $priorV6 = $snap['IPv6']
        $prevApplied = @()
    }

    $rollbackCtx = @{ StateWritten = $false }
    $rollback = {
        try {
            if ($hadState -and -not $adapterChanged -and $prevApplied.Count -gt 0) {
                Set-AdapterDnsState -InterfaceIndex $targetIdx -Servers $prevApplied
                if ($rollbackCtx.StateWritten) { Write-JsonAtomic -Path $StateFile -Object $prevState }
            } else {
                Set-AdapterDnsState -InterfaceIndex $targetIdx -PriorIpv4 $priorV4 -PriorIpv6 $priorV6
                if ($rollbackCtx.StateWritten -or $adapterChanged) { Remove-Item -Path $StateFile -Force -ErrorAction SilentlyContinue }
            }
        } catch {}
    }.GetNewClosure()

    try {
        Set-AdapterDnsState -InterfaceIndex $targetIdx -Servers $Servers
    } catch {
        & $rollback
        Fail "Failed to apply DNS via $ManagerName; rolled back to previous DNS." $EXIT_BACKEND
    }

    if (-not (Test-DnsLookup)) {
        & $rollback
        Fail "DNS lookup check failed ($TestDomain); rolled back to previous DNS." $EXIT_LOOKUP
    }

    $newState = @{
        active          = $true
        interface_index = $targetIdx
        interface_alias = $targetAlias
        applied_servers = @($Servers)
        prior_ipv4      = $priorV4
        prior_ipv6      = $priorV6
    }
    try {
        Write-JsonAtomic -Path $StateFile -Object $newState
        $rollbackCtx.StateWritten = $true
    } catch {
        & $rollback
        Fail "Failed to write state file: $StateFile" $EXIT_ABORT
    }
    return @{ Alias = $targetAlias; Rollback = $rollback }
}

function Cmd-On([string[]]$CmdArgs) {
    foreach ($a in $CmdArgs) {
        if ($a -eq '--no-verify') { $script:NoVerify = $true }
        else { Fail "Unknown option or argument for dns-on: $a (run dns-set first to save servers; Usage: dns-on [--no-verify] [-h|--help])" $EXIT_USAGE }
    }
    $saved = Read-SavedServers
    $target = if ($saved.Count -gt 0) { $saved } else { $Presets['cloudflare'] }
    $res = Invoke-ApplyAndVerify -Servers $target
    Write-Output "Custom DNS enabled: $($target -join ' ') (adapter: $($res.Alias), backend: $ManagerName)."
}

function Cmd-Off([string[]]$CmdArgs) {
    if ($CmdArgs.Count -gt 0) { Fail "Unknown option for dns-off: $($CmdArgs[0]) (Usage: dns-off [-h|--help])" $EXIT_USAGE }
    $st = Read-State
    if (-not $st) {
        Write-Output "Custom DNS is already off (backend: $ManagerName)."
        return
    }
    try {
        Set-AdapterDnsState -InterfaceIndex ([int]$st.interface_index) -PriorIpv4 $st.prior_ipv4 -PriorIpv6 $st.prior_ipv6
    } catch {
        Fail "Failed to restore DNS via $ManagerName." $EXIT_BACKEND
    }
    Remove-Item -Path $StateFile -Force -ErrorAction SilentlyContinue
    Write-Output "Custom DNS disabled; original DNS restored (adapter: $($st.interface_alias), backend: $ManagerName)."
}

function Cmd-Set([string[]]$CmdArgs) {
    $pos = @()
    foreach ($a in $CmdArgs) {
        if ($a -eq '--no-verify') { $script:NoVerify = $true }
        elseif ($a.StartsWith('-')) { Fail "Unknown option for dns-set: $a (Usage: dns-set [--no-verify] <server|preset> [server...])" $EXIT_USAGE }
        else { $pos += $a }
    }
    if ($pos.Count -eq 0) { Fail 'No DNS servers specified (Usage: dns-set [--no-verify] <server|preset> [server...]).' $EXIT_NOARGS }

    $servers = @()
    if ($pos.Count -eq 1 -and $Presets.ContainsKey($pos[0])) {
        $servers = $Presets[$pos[0]]
    } else {
        if (-not (Test-ValidServers $pos)) {
            Fail "Invalid DNS IP address or unknown preset: $($pos -join ' ')" $EXIT_INVALID
        }
        $servers = $pos
    }

    $msg = "Saved DNS servers: $($servers -join ' ') (run dns-on to activate)."
    $applyRes = $null
    $st = Read-State
    if ($st) {
        $applyRes = Invoke-ApplyAndVerify -Servers $servers
        $msg = "Saved and applied DNS servers: $($servers -join ' ') (adapter: $($applyRes.Alias), backend: $ManagerName)."
    }

    try {
        Write-JsonAtomic -Path $ConfigFile -Object @{ servers = @($servers) }
    } catch {
        if ($applyRes -and $applyRes.Rollback) { & $applyRes.Rollback }
        Fail "Failed to write config file: $ConfigFile" $EXIT_ABORT
    }
    Write-Output $msg
}

function Cmd-Status([string[]]$CmdArgs) {
    $fast = $false
    foreach ($a in $CmdArgs) {
        if ($a -eq '--fast') { $fast = $true }
        else { Fail "Unknown option for dns-status: $a (Usage: dns-status [--fast] [-h|--help])" $EXIT_USAGE }
    }
    $st = Read-State
    $stateStr = if ($st) { 'on' } else { 'off' }
    $adapter = Get-ActiveAdapter
    $mgr = if ($adapter) { $ManagerName } else { 'unknown' }
    $activeList = @()
    if ($st -and $st.applied_servers) {
        $activeList = @($st.applied_servers)
    } elseif ($adapter) {
        $allAddr = @(Get-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -ErrorAction SilentlyContinue)
        foreach ($entry in $allAddr) {
            if ($entry.ServerAddresses) { $activeList += @($entry.ServerAddresses) }
        }
    }
    $serversStr = if ($activeList.Count -gt 0) { $activeList -join ' ' } else { 'none' }
    $savedList = Read-SavedServers
    $savedStr = if ($savedList.Count -gt 0) { $savedList -join ' ' } else { 'none' }
    $lookupStr = if ($fast) { 'skipped' } elseif (Test-DnsLookup -Attempts 1 -TimeoutMs 1000) { 'ok' } else { 'failed' }
    Write-Output "Custom DNS : $stateStr"
    Write-Output "Servers    : $serversStr"
    Write-Output "Saved      : $savedStr"
    Write-Output "Manager    : $mgr"
    Write-Output "Lookup     : $lookupStr"
}

function Cmd-Presets([string[]]$CmdArgs) {
    if ($CmdArgs.Count -gt 0) { Fail "Unknown option for presets: $($CmdArgs[0]) (Usage: dnsctl presets [-h|--help])" $EXIT_USAGE }
    foreach ($name in $PresetOrder) {
        Write-Output ("{0,-12} {1}" -f $name, ($Presets[$name] -join ' '))
    }
}

function Show-Help([string]$Sub) {
    $presetList = $PresetOrder -join ', '
    switch ($Sub) {
        'on'      { Write-Output "Usage: dns-on [--no-verify] [-h|--help]`nEnable saved custom DNS (defaults to cloudflare if unset)." }
        'off'     { Write-Output "Usage: dns-off [-h|--help]`nRestore the original system DNS (DHCP or previous static)." }
        'set'     { Write-Output "Usage: dns-set [--no-verify] <server|preset> [server...] | [-h|--help]`nSave IPv4/IPv6 servers or a built-in preset ($presetList) and apply if active." }
        'status'  { Write-Output "Usage: dns-status [--fast] [-h|--help]`nShow custom DNS state, active servers, DNS manager, and test lookup." }
        'presets' { Write-Output "Usage: dnsctl presets [-h|--help]`nList built-in DNS presets and their server IP addresses." }
        default   { Write-Output "Usage: dnsctl <on|off|set|status|presets> [options]`nCommands: dns-on, dns-off, dns-set, dns-status. Presets: $presetList." }
    }
}

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $pr = New-Object Security.Principal.WindowsPrincipal($id)
    return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Invoke-Elevated([string[]]$ForwardArgs) {
    if ($env:DNSCTL_SKIP_ELEVATION -eq '1' -or (Test-IsAdmin)) { return }
    $id = [System.Guid]::NewGuid().ToString('N')
    $outFile = Join-Path $env:TEMP "dnsctl-out-$id.txt"
    $errFile = Join-Path $env:TEMP "dnsctl-err-$id.txt"
    $codeFile = Join-Path $env:TEMP "dnsctl-code-$id.txt"
    $outQ = $outFile -replace "'", "''"
    $errQ = $errFile -replace "'", "''"
    $codeQ = $codeFile -replace "'", "''"
    $argStr = ($ForwardArgs | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ' '
    $inner = "& '$($PSCommandPath -replace "'", "''")' $argStr > '$outQ' 2> '$errQ'; `$LASTEXITCODE | Out-File -FilePath '$codeQ' -Encoding ascii"
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($inner))
    try {
        $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded) -Verb RunAs -Wait -PassThru -WindowStyle Hidden
        if (Test-Path $outFile) { Get-Content -Path $outFile | ForEach-Object { Write-Output $_ } }
        if (Test-Path $errFile) { Get-Content -Path $errFile | ForEach-Object { [Console]::Error.WriteLine($_) } }
        $exitCode = $proc.ExitCode
        if (Test-Path $codeFile) {
            $parsedCode = 0
            if ([int]::TryParse((Get-Content -Path $codeFile -Raw).Trim(), [ref]$parsedCode)) {
                $exitCode = $parsedCode
            }
        }
        exit $exitCode
    } catch {
        Fail 'Administrator privileges required (UAC cancelled or unavailable).' $EXIT_NOADMIN
    } finally {
        Remove-Item -Path $outFile, $errFile, $codeFile -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-WithLock([scriptblock]$Action) {
    $createdNew = $false
    $mutex = $null
    $acquired = $false
    try {
        $mutex = New-Object System.Threading.Mutex($false, 'Global\dnsctl.lock', [ref]$createdNew)
        $acquired = $mutex.WaitOne(0)
        if (-not $acquired) { Fail 'Another dnsctl command is already running.' $EXIT_LOCKED }
        & $Action
    } catch [System.Threading.AbandonedMutexException] {
        $acquired = $true
        & $Action
    } finally {
        if ($mutex) {
            if ($acquired) { try { $mutex.ReleaseMutex() } catch {} }
            $mutex.Dispose()
        }
    }
}

# Main dispatch
$Sub = if ($args.Count -gt 0) { [string]$args[0] } else { '' }
$Rest = if ($args.Count -gt 1) { [string[]]$args[1..($args.Count - 1)] } else { @() }

if ($Sub -in @('', '-h', '--help', 'help')) { Show-Help ''; exit 0 }
foreach ($a in $Rest) {
    if ($a -in @('-h', '--help')) { Show-Help $Sub; exit 0 }
}

switch ($Sub) {
    'on'      { Invoke-Elevated $args; Invoke-WithLock { Cmd-On $Rest } }
    'off'     { Invoke-Elevated $args; Invoke-WithLock { Cmd-Off $Rest } }
    'set'     { Invoke-Elevated $args; Invoke-WithLock { Cmd-Set $Rest } }
    'status'  { Cmd-Status $Rest }
    'presets' { Cmd-Presets $Rest }
    default   { Fail "Unknown command: $Sub (Usage: dnsctl <on|off|set|status|presets> [-h|--help])" $EXIT_USAGE }
}
