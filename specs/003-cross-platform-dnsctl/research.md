# Research & Architectural Decisions: Cross-Platform `dnsctl`

**Feature**: `003-cross-platform-dnsctl` | **Date**: 2026-12-16

## 1. Unified `curl` Installation Entry Point (OS Auto-Detection)

- **Decision**: Use a single polyglot bootstrap script at the repository root (`install`) that is valid in both POSIX `bash`/`sh` and Windows `cmd.exe`, hosted on any static URL (e.g., GitHub Raw).
- **Rationale**:
  - Works on static hosting (no server-side `User-Agent` inspection or custom web server needed).
  - On **Linux** (`curl -fsSL <URL>/install | bash`): `bash` checks `uname -s`. On `Linux`, it fetches and runs `linux/install.sh`. On `MINGW*`/`MSYS*`/`CYGWIN*` (Git Bash on Windows), it invokes `powershell.exe` to fetch and run `windows/install.ps1`.
  - On **Windows 11** (`curl.exe -fsSL <URL>/install -o "%TEMP%\dnsctl-install.cmd" && "%TEMP%\dnsctl-install.cmd"` in CMD, or `; & "$env:TEMP\dnsctl-install.cmd"` in PowerShell 5.1+): `cmd.exe` skips the POSIX branch and invokes `powershell.exe -NoProfile -ExecutionPolicy Bypass` to fetch and run `windows/install.ps1`.
  - Unsupported OSes (e.g., `Darwin`/macOS) fail immediately with a clear error naming the supported platforms (`Linux` and `Windows 11`).
- **Alternatives Considered**:
  - *Server-side User-Agent detection*: Rejected because GitHub Raw / static CDNs do not support dynamic routing by `User-Agent`, and `curl.exe` vs PowerShell `curl` send different headers.
  - *Separate install URLs only*: Rejected because the requirement specifies a single `curl` link that auto-detects the OS.

## 2. Clean Separation of Linux and Windows 11 Codebases

- **Decision**: Separate platform implementations into `linux/` and `windows/` directories at the repository root, with zero shared runtime code.
- **Rationale**:
  - Linux (`bash`, `openresolv`, `NetworkManager`, `flock`, `sudo`, `/etc/dnsctl.conf`) and Windows 11 (`PowerShell 5.1+`, `NetTCPIP`/`DnsClient`, `Mutex`, UAC, `%ProgramData%\dnsctl`) have completely different system primitives.
  - Keeping them in separate directories guarantees that edits to Windows 11 never risk regressing Linux's 76 passing tests, and vice versa.
- **Alternatives Considered**:
  - *Rewriting both in Go/Rust/Python*: Rejected as unnecessary complexity; requires a build/release pipeline, binary distribution, or Python runtime on Windows 11. Native `bash` on Linux and built-in `PowerShell 5.1` on Windows 11 require zero external runtimes.

## 3. Windows 11 DNS Switching & Exact Rollback

- **Decision**: Implement Windows 11 logic in `windows/bin/dnsctl.ps1` using built-in `NetTCPIP` and `DnsClient` cmdlets (`Get-NetRoute`, `Get-DnsClientServerAddress`, `Set-DnsClientServerAddress`, `Resolve-DnsName`, `Clear-DnsClientCache`).
- **Rationale**:
  - Built into Windows 11 out of the box (no `netsh` localized string parsing, full IPv4 + IPv6 support).
  - **Active Adapter Selection**: Query `Get-NetRoute -DestinationPrefix '0.0.0.0/0'` (or `'::/0'`) joined with active `Up` interfaces, picking the lowest combined metric (`InterfaceMetric + RouteMetric`). This automatically targets the user's active Wi-Fi or Ethernet connection without forcing them to pass adapter names.
  - **Exact Prior State Snapshot**: Before applying custom DNS, save a JSON snapshot (`state.json`) recording `InterfaceIndex`, `InterfaceAlias`, and per-family (`IPv4`/`IPv6`) prior mode (`DHCP` vs `Static`) and prior server list. `dns-off` and rollback use `-ResetServerAddresses` when prior mode was `DHCP`, or `-ServerAddresses <list>` when prior mode was `Static`.
  - **Verification**: Flush client cache (`Clear-DnsClientCache`) and retry `Resolve-DnsName example.com -DnsOnly` up to 3 times with 1s delay. On failure, roll back immediately to the snapshot.
- **Alternatives Considered**:
  - *`netsh interface ip set dns`*: Rejected because output is localized on non-English Windows 11 systems and IPv6 handling is separate/clunky.
  - *Applying to all adapters*: Rejected because modifying disconnected, virtual, or VPN adapters causes unintended side effects.

## 4. Windows 11 CLI Wrappers, Elevation, and Locking

- **Decision**:
  - Install `dnsctl.ps1` and five `.cmd` wrappers (`dnsctl.cmd`, `dns-on.cmd`, `dns-off.cmd`, `dns-set.cmd`, `dns-status.cmd`) into `%LocalAppData%\dnsctl\bin` and add it to the User `PATH`.
  - `dns-status` runs without Administrator privileges.
  - Mutating commands (`dns-on`, `dns-off`, `dns-set`) check for Administrator role; if not elevated, they re-launch via `Start-Process powershell.exe -Verb RunAs -Wait` using a temporary output file so stdout/stderr and the exact exit code are relayed back to the user's original terminal.
  - Single-instance locking uses a named `System.Threading.Mutex` (`Global\dnsctl.lock`).
- **Rationale**:
  - `.cmd` wrappers work seamlessly in Command Prompt (`cmd.exe`), PowerShell 5.1+, and Windows Terminal without requiring the user to change global PowerShell `ExecutionPolicy` (`-ExecutionPolicy Bypass` is passed inside the `.cmd` wrapper).
  - Relaying output across UAC elevation preserves the same clean single-terminal UX as `sudo` on Linux.
