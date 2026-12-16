**English** | [فارسی](windows.fa.md) | [← Back to README](../README.md)

# dnsctl — Windows 11 Detailed Guide

This document describes the exact behavior of `dnsctl` on Windows 11, derived strictly from `install`, `windows/install.ps1`, `windows/uninstall.ps1`, `windows/wrappers/dnsctl.cmd`, and `windows/bin/dnsctl.ps1`.

## 1. Components

| Component | Role |
| --- | --- |
| `install` | Polyglot launcher: when run from Command Prompt/PowerShell (via `curl.exe ... -o "%TEMP%\dnsctl-install.cmd"`) or Git Bash (`MINGW*`/`MSYS*`/`CYGWIN*`), runs local `windows/install.ps1` or fetches and executes it via `powershell.exe`. |
| `windows/install.ps1` | Copies `dnsctl.ps1`, `uninstall.ps1`, and `dnsctl.cmd` into `%LocalAppData%\dnsctl`, generates `dns-on.cmd`, `dns-off.cmd`, `dns-set.cmd`, and `dns-status.cmd`, and appends `%LocalAppData%\dnsctl\bin` to User `PATH`. |
| `windows/wrappers/dnsctl.cmd` | Thin `.cmd` launcher invoking `powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0dnsctl.ps1" %*`. |
| `windows/bin/dnsctl.ps1` | Main PowerShell CLI (`$ErrorActionPreference = 'Stop'`). Handles UAC elevation, `Global\dnsctl.lock` Mutex, active default-route adapter selection, per-family IPv4/IPv6 snapshot/restore (`Set-AdapterDnsState`), and DNS verification. |
| `windows/uninstall.ps1` | Runs `dnsctl.ps1 off` if `state.json` exists, removes `%LocalAppData%\dnsctl\bin` from User `PATH`, and deletes `%LocalAppData%\dnsctl` and `%ProgramData%\dnsctl`. |

## 2. Step-by-Step Behavior

### Installation & Updating
1. Creates `%LocalAppData%\dnsctl\bin` (or `$env:DNSCTL_INSTALL_DIR\bin`).
2. Installs `dnsctl.ps1`, `uninstall.ps1`, `dnsctl.cmd`, and generates `dns-on.cmd`, `dns-off.cmd`, `dns-set.cmd`, and `dns-status.cmd`.
3. Appends `%LocalAppData%\dnsctl\bin` to the User `Path` environment variable (`HKCU\Environment\Path`) unless `DNSCTL_SKIP_PATH=1`.
4. Updating is identical to reinstalling: running `windows\install.ps1` overwrites the installed scripts without modifying `%ProgramData%\dnsctl\config.json` or `state.json`.

### Active Adapter Selection (`Get-ActiveAdapter`)
1. Queries `Get-NetRoute -DestinationPrefix '0.0.0.0/0'` (falls back to `'::/0'` if no IPv4 default route exists).
2. Filters to `Get-NetAdapter` entries where `Status -eq 'Up'`.
3. Picks the adapter with the lowest `RouteMetric + InterfaceMetric` (`Select-Object -First 1`).

### `dns-set [--no-verify] <server|preset> [server...]`
1. Triggers UAC elevation (`Invoke-Elevated`) if not already Administrator (and `DNSCTL_SKIP_ELEVATION` is not `'1'`), then acquires `Global\dnsctl.lock` Mutex.
2. Validates arguments: accepts a single preset (`cloudflare`, `google`, `quad9`) or valid IPv4/IPv6 addresses.
3. Checks `%ProgramData%\dnsctl\state.json`:
   - If **active**: applies the new servers via `Set-AdapterDnsState`, verifies lookup (unless `--no-verify`), and updates `state.json`. On failure, rolls back to `applied_servers` or `prior_ipv4`/`prior_ipv6` (and if the active adapter changed and the new adapter fails, clears `state.json`).
   - If **inactive**: skips modifying the adapter.
4. Atomically writes `{ "servers": [...] }` to `%ProgramData%\dnsctl\config.json`. If writing `config.json` fails after applying DNS, invokes the rollback closure and exits `10`.

### `dns-on [--no-verify]`
1. Rejects any positional arguments (exits `1` with a reminder to run `dns-set` first).
2. Elevates via UAC if needed and acquires `Global\dnsctl.lock` Mutex.
3. Reads `%ProgramData%\dnsctl\config.json` (falls back to `cloudflare`: `1.1.1.1`, `1.0.0.1` if missing or invalid).
4. If `state.json` points to a different adapter index than the current active adapter, restores the old adapter first.
5. Snapshots prior per-family DNS state (`Get-AdapterDnsSnapshot`) from Windows TCP/IP registry keys (`Tcpip` and `Tcpip6` `NameServer` values, falling back to `Get-DnsClientServerAddress` if static list is empty).
6. Applies servers via `Set-AdapterDnsState` (`Set-DnsClientServerAddress`, resetting any non-applied family with `-ResetServerAddresses` first so stale servers do not leak) and runs `Clear-DnsClientCache`.
7. Verifies lookup via `Resolve-DnsName -Name $TestDomain -DnsOnly` up to 3 times (`200ms`, `500ms` backoff) unless `--no-verify` is passed.
8. Atomically writes `state.json` (on write failure or verification failure, rolls back adapter DNS and clears `state.json` if an adapter switch failed).

### `dns-off`
1. Elevates via UAC if needed and acquires `Global\dnsctl.lock` Mutex.
2. Reads `state.json`. If inactive/missing, prints `Custom DNS is already off` and exits `0`.
3. Calls `Set-AdapterDnsState` with `prior_ipv4` and `prior_ipv6`: if either family was `dhcp`, resets first via `-ResetServerAddresses`, then re-applies any `static` family servers and clears the DNS cache.
4. Deletes `%ProgramData%\dnsctl\state.json`.

### `dns-status [--fast]` & `dnsctl presets`
- `dns-status [--fast]`: Does **not** require Administrator privileges or Mutex. Prints 5 lines:
  1. `Custom DNS` (`on` / `off`)
  2. `Servers` (from `state.json` or `Get-DnsClientServerAddress`, or `none`)
  3. `Saved` (from `config.json` or `none`)
  4. `Manager` (`Windows-DnsClient` or `unknown`)
  5. `Lookup` (`ok` / `failed` bounded to `1000ms` via `[System.Net.Dns]::GetHostAddressesAsync`, or `skipped` when `--fast` is passed)
- `dnsctl presets`: Does **not** require Administrator privileges. Lists `cloudflare`, `google`, and `quad9` with their IP addresses.

## 3. Environment Variables & Flags

| Name | Default | Purpose |
| --- | --- | --- |
| `DNSCTL_INSTALL_DIR` | `%LocalAppData%\dnsctl` | Install/uninstall root directory. |
| `DNSCTL_DATA_DIR` | `%ProgramData%\dnsctl` | Directory for `config.json` and `state.json`. |
| `DNSCTL_TEST_DOMAIN` | `example.com` | Domain used by lookup verification. |
| `DNSCTL_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/main` | Base URL for remote `install.ps1` downloads. |
| `DNSCTL_SKIP_PATH` | *(unset)* | Set to `1` to skip modifying User `PATH` during install/uninstall. |
| `DNSCTL_SKIP_ELEVATION` | *(unset)* | Set to `1` to skip UAC elevation (used by tests). |
| `--no-verify` | *(off)* | Skips lookup verification on `dns-on` and `dns-set`. |
| `--fast` | *(off)* | Skips the `1000ms` lookup probe in `dns-status` (`Lookup     : skipped`). |

## 4. Files, Directories & Registry Touched

| Path | Action | Purpose | When It Happens |
| --- | --- | --- | --- |
| `%LocalAppData%\dnsctl\bin\` | Create / Delete | Holds `dnsctl.ps1` and `.cmd` wrappers | Created on `install.ps1`; deleted on `uninstall.ps1` |
| `%LocalAppData%\dnsctl\uninstall.ps1` | Create / Delete | Uninstaller script | Created on `install.ps1`; deleted on `uninstall.ps1` |
| `%ProgramData%\dnsctl\config.json` | Create / Read / Overwrite / Delete | Stores `{ "servers": [...] }` | Written on `dns-set`; read on `dns-on`, `dns-status`; deleted on `uninstall.ps1` |
| `%ProgramData%\dnsctl\state.json` | Create / Read / Delete | Stores active state + `prior_ipv4` / `prior_ipv6` snapshot | Created on `dns-on`/`dns-set`; deleted on `dns-off`, failed adapter switch, or `uninstall.ps1` |
| `%ProgramData%\dnsctl\*.tmp.<guid>` | Create / Rename / Delete | Atomic JSON write temp file | During `Write-JsonAtomic` |
| `%TEMP%\dnsctl-out-*.txt`, `dnsctl-err-*.txt`, `dnsctl-code-*.txt` | Create / Read / Delete | Captures stdout, stderr, and exit code across UAC elevation | During `Invoke-Elevated`; deleted in `finally` |
| `HKCU\Environment\Path` | Read / Modify | Adds or removes `%LocalAppData%\dnsctl\bin` in User `PATH` | `install.ps1` / `uninstall.ps1` |
| `HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip[6]\Parameters\Interfaces\<GUID>` | Read (updated indirectly by `Set-DnsClientServerAddress`) | Snapshots `NameServer` to distinguish DHCP vs. static DNS | `Get-AdapterDnsSnapshot` on `dns-on` |

## 5. OS Changes & Privilege Requirements

- **Administrator / UAC required**: `dns-on`, `dns-off`, `dns-set` (auto-prompts via UAC `Start-Process -Verb RunAs -EncodedCommand`).
- **No Administrator required**: `install.ps1` (installs per-user in `%LocalAppData%` and User `PATH`), `dns-status`, `dnsctl presets`, and `--help`.
- **Services & Cache**: No Windows services are installed. `Clear-DnsClientCache` is called on apply and restore.
- **Mutex**: Acquires `Global\dnsctl.lock` during mutating commands.

## 6. Reboot Persistence, Backups & Manual Reversion

- **DOES persist across reboot**:
  - Windows adapter DNS settings applied by `Set-DnsClientServerAddress` persist across reboots until `dns-off` is run.
  - `%ProgramData%\dnsctl\config.json` and `state.json` persist across reboots so `dns-off` can still restore your exact prior state after a restart.
- **Cannot always be deleted without elevation**: `windows/uninstall.ps1` attempts to run `dnsctl.ps1 off` and delete `%ProgramData%\dnsctl`. If UAC is cancelled or permissions prevent deletion, it prints a warning to stderr instructing you to remove `%ProgramData%\dnsctl` manually from an elevated Administrator terminal.
- **Manual Reversion** (if `dns-off` cannot run):
  1. Open **Settings → Network & internet → <Adapter> → DNS server assignment → Edit**, set back to **Automatic (DHCP)** or your prior static IPs (or run `Set-DnsClientServerAddress -InterfaceIndex <idx> -ResetServerAddresses` in an elevated PowerShell).
  2. Delete `%ProgramData%\dnsctl\state.json`.

## 7. Troubleshooting (Exit Codes)

| Exit Code | Error Message / Cause | Resolution |
| --- | --- | --- |
| `1` | `Unknown option...` or `Unknown command...` | Check syntax with `dnsctl --help` (pass servers to `dns-set`, not `dns-on`). |
| `2` | `Administrator privileges required (UAC cancelled or unavailable).` | Accept the UAC prompt or run from an elevated Administrator terminal. |
| `3` | `No active network adapter with a default route found.` | Ensure Wi-Fi or Ethernet is connected (`Status -eq 'Up'`) with a default route. |
| `4` | `Invalid DNS IP address or unknown preset...` | Use `cloudflare`, `google`, `quad9`, or valid IPv4/IPv6 addresses. |
| `5` | `No DNS servers specified...` | Pass at least one preset or IP address to `dns-set`. |
| `6` | `Another dnsctl command is already running.` | Wait for the concurrent `dnsctl` process holding `Global\dnsctl.lock` to finish. |
| `7` | `Failed to apply/restore DNS via Windows-DnsClient` | Verify adapter exists and you have Administrator privileges. |
| `8` | `DNS lookup check failed (<domain>); rolled back...` | Target DNS could not resolve `DNSCTL_TEST_DOMAIN`. Check connectivity, set `DNSCTL_TEST_DOMAIN`, or pass `--no-verify`. |
| `10` | `Failed to write config/state file` | Check permissions and disk space in `%ProgramData%\dnsctl`. |
