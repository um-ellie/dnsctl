# Feature Specification: Unified `dns` CLI Redesign, Home-First Storage & Verifiable Uninstall

**Feature Branch**: `013-dns-cli-redesign`

**Created**: 2026-12-25

**Status**: Draft

**Input**: User description: "بازطراحی کامل دستورات . می خوام کل دستورات dns-on , بقیه ... تبدیل به دستورهای dns on یا dns off و غیره بشن. سیستم پاک کردن کامل برنامه باید درست مثل سیستم نصب از حالت لینک curl هم پشتیبانی کنه. سیستم uninstall کامل چک شود تا مطمئن شویم همه تغییرات انجام شده به صورت کامل به حالت قبل دستکاری اپ برمیگردد. اسکریپت باید ساده و راحت و امن باشد. در نظر داشته باشید که این اپ در اصل بیشترین حالت استفاده آن برای dns های خصوصی کاربر و یا ست کردن dns های شخصی می باشد. فایل های باید در بیشترین حالت امکان در پوشه های Home هر کاربر ذخیره شوند و باید تا حد امکان از دستکاری فایل های اصلی سیستم عامل جلوگیری شود. کاربر باید در جریان کامل تغییراتی که اسکریپت و اپ انجام میدهند قرار گیرد. تا حد خیلی زیادی از پیچیدگی ها دوری کنید. با توجه به گفته های بالا بهترین پیشنهاد خودتون رو برای بهتر کردن اسکریپت و برنامه به من ارائه بدید."

## Clarifications

### Session 2026-12-25

- Q: Should legacy `dnsctl` and `dns-on`/`dns-off`/`dns-set`/`dns-status` commands be removed completely, or kept temporarily as compatibility aliases? → A: Remove completely and install only `dns`; `uninstall` still detects and removes any leftover legacy binaries, symlinks, and config files from prior versions.
- Q: Should personal DNS configuration stay a single saved default entry, or support lightweight named profiles stored in the user's Home directory? → A: Keep a single saved personal DNS server list in the user's Home directory (`dns set <ip> [ip...]`), with optional built-in presets.
- Q: Should `dns on` refuse and instruct the user to configure their personal DNS first when no personal DNS is saved, or fall back to a built-in public preset? → A: Refuse with a clear error message instructing the user to run `dns set <ip>` first; never silently route traffic to a third-party public DNS.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Unified Space-Separated `dns` Commands (Priority: P1)

As a Linux user managing personal or private DNS servers, I interact with the tool through a single, intuitive command name (`dns`) followed by plain-English subcommands (`dns on`, `dns off`, `dns set`, `dns status`, `dns presets`, `dns help`, and `dns uninstall`) instead of memorizing multiple separate hyphenated commands.

**Why this priority**: Replacing fragmented hyphenated commands with a single cohesive command surface makes the tool immediately easier to learn, remember, discover, and maintain.

**Independent Test**: Install the redesigned tool, run each subcommand (`dns on`, `dns off`, `dns set`, `dns status`, `dns presets`, `dns help`, `dns uninstall`) and invalid arguments, and verify consistent behavior, help output, and error messages.

**Acceptance Scenarios**:

1. **Given** the tool is installed, **When** the user runs `dns help` or `dns` with no arguments, **Then** a concise usage guide lists all available subcommands, short descriptions, and examples oriented around setting and toggling personal DNS servers.
2. **Given** the user wants to configure personal DNS servers, **When** the user runs `dns set <ip> [ip...]` (or a preset name), **Then** the addresses are validated, saved to the user's personal configuration in their Home directory, and applied immediately only if custom DNS is currently enabled.
3. **Given** the user wants to enable, inspect, or disable custom DNS, **When** the user runs `dns on`, `dns status`, or `dns off`, **Then** each subcommand performs its single clear responsibility with consistent help support (`--help` / `-h`).
4. **Given** a fresh install or an upgrade from the previous hyphenated commands (`dnsctl`, `dns-on`, `dns-off`, `dns-set`, `dns-status`), **When** installation completes, **Then** only the single `dns` command is installed (no legacy `dnsctl` or `dns-*` aliases are created), and the uninstaller still detects and removes any leftover legacy binaries, symlinks, or config files from prior versions.
5. **Given** a user works with personal or private DNS addresses, **When** configuring DNS servers via `dns set <ip> [ip...]`, **Then** a single personal DNS server list is saved in the user's Home directory (no profile management commands or multi-profile complexity), with built-in presets available as an optional shortcut.
6. **Given** a user has not yet saved any personal DNS server, **When** the user runs `dns on`, **Then** the command refuses to change system DNS, never falls back to a third-party public resolver, prints a clear message instructing the user to run `dns set <ip>` first, and exits with a failure status.

---

### User Story 2 - Complete, Verifiable Local & Remote Uninstall (Priority: P1)

As a user who wants to completely remove the application, I can uninstall it either from a local repository clone or via a single remote download link (matching the remote installer experience), and trust that every single OS change made by the app is reverted and every created file is removed—with honest verification reporting if anything remains.

**Why this priority**: Users modifying system DNS require total confidence that removing the tool cleanly restores their exact prior system state and leaves no hidden configuration, leftover files, or half-reverted DNS settings—even if the installed command is already deleted or broken.

**Independent Test**: Enable custom DNS under each supported DNS manager, run the uninstaller in both local mode and remote-link mode (including scenarios where the installed executable is missing, legacy files exist, or elevated permissions are denied), and verify that active DNS is restored immediately, zero app-managed files remain, and any unremovable item triggers an explicit warning and failure status.

**Acceptance Scenarios**:

1. **Given** a user installed the tool remotely without keeping a local copy of the repository, **When** the user runs the remote uninstall link (such as via `curl`), **Then** the uninstaller downloads and executes cleanly on Linux, rejects non-Linux systems, cleans up its temporary download workspace, and performs a full verified uninstall.
2. **Given** custom DNS is currently enabled via any supported DNS manager (`openresolv`, `NetworkManager`, or `systemd-resolved`)—even if the main `dns` executable was already deleted or corrupted—**When** the uninstaller runs, **Then** it directly reverts the active DNS manager entry AND triggers the manager to reload/revert immediately so original DNS resolution takes effect without waiting for a reboot.
3. **Given** legacy files from earlier versions exist (such as old global config, old runtime files, atomic temporary staging leftovers, or old hyphenated command shortcuts), **When** the uninstaller runs, **Then** it detects and removes those leftover artifacts too and removes empty app-owned directories inside the user's Home folder.
4. **Given** the uninstaller finishes attempting reversion and deletion, **When** it runs its post-uninstall verification check, **Then** it checks that no active DNS manager override and no app-owned files remain; if all checks pass it reports complete restoration and exits successfully, and if ANY item could not be reverted or deleted (for example due to declined elevation or a stopped DNS manager) it lists every remaining item, provides the manual reversion command, and exits with a failure status.
5. **Given** a user runs the uninstaller when the app is not installed or already partially removed, **When** no active DNS changes or app files are found, **Then** the uninstaller completes safely without errors and clearly reports that nothing remained to remove.

---

### User Story 3 - Home-Directory-First Storage & Minimal OS Footprint (Priority: P1)

As a security- and privacy-conscious Linux user, all of my personal DNS settings and app files live inside my own Home directory by default, saving personal settings does not require administrator privileges when custom DNS is inactive, and core operating system directories are never cluttered with persistent app configuration files.

**Why this priority**: Minimizing modifications to system directories directly reduces risk, improves privacy on multi-user systems, lowers privilege prompts, and keeps uninstallation trivial and reliable.

**Independent Test**: Inspect all files created during install, `dns set` (while off), `dns on`, `dns off`, and `dns uninstall` across two different users on the same system; confirm personal configs remain isolated in each user's Home folder, zero persistent app config files exist in system directories, and `dns on` with elevated privileges still reads the invoking user's personal configuration.

**Acceptance Scenarios**:

1. **Given** a standard non-root user installs the tool and runs `dns set <ip>`, **When** custom DNS is currently disabled, **Then** the executable is installed in the user's local binary folder and personal DNS settings are saved inside the user's Home configuration folder without requesting administrator privileges.
2. **Given** two different users on the same machine save different personal DNS servers, **When** each user checks `dns status`, **Then** each user sees only their own saved personal DNS configuration from their own Home directory.
3. **Given** a non-root user has saved personal DNS servers in their Home directory and runs `dns on`, **When** the command elevates privileges to update the active Linux DNS manager, **Then** it reads the invoking user's Home configuration (never losing it or switching to the administrator's Home directory) and applies those exact personal servers.
4. **Given** custom DNS is turned off (`dns off`) or uninstalled, **When** inspecting system configuration directories, **Then** zero persistent app configuration or DNS override files remain in system directories.
5. **Given** an existing user still has a legacy global configuration file from an older version, **When** the user runs the new tool or migrates, **Then** the user is clearly informed about the legacy file location and how to move it to their Home directory or let `dns uninstall` remove it.

---

### User Story 4 - Full Transparency & Plain-Language Change Reporting (Priority: P2)

As a user running an installer, DNS switch, or uninstaller, I see a clear, plain-language summary of every change made—including exact file paths created, updated, or deleted, which DNS manager was updated, what servers were applied or restored, and the outcome of post-change verification—without hidden side effects or silent failures.

**Why this priority**: Users entrust DNS tools with all network name resolution; clear visibility into every touchpoint builds trust and eliminates guesswork during troubleshooting.

**Independent Test**: Run install, `dns set`, `dns on` (success and simulated lookup failure), `dns off`, `dns status`, and uninstall, inspecting output to confirm every touched path, DNS manager action, rollback step, and verification outcome is explicitly reported.

**Acceptance Scenarios**:

1. **Given** a user runs the installer, **When** installation completes, **Then** the output lists every installed file/shortcut path, confirms no shell startup files or system DNS settings were modified, and notes whether the user's local binary folder is missing from their command search path.
2. **Given** a user runs `dns set`, `dns on`, or `dns off`, **When** the operation completes, **Then** the output states the exact DNS manager used, the previous and new active DNS state/servers, any file written or removed (with exact path), and the verification result.
3. **Given** DNS activation fails, lookup verification fails, or the user interrupts the command mid-change, **When** automatic rollback runs, **Then** the tool restores the exact previous DNS state and clearly explains what failed, that rollback ran, and whether prior DNS was successfully restored.
4. **Given** a user runs `dns uninstall`, **When** cleanup runs, **Then** each reversion and deletion step is displayed as it happens, followed by a concise verification summary confirming either a completely clean system or listing exact remaining items.

---

### User Story 5 - Simple, Safe Private-DNS Workflow & Updated Bilingual Docs (Priority: P3)

As a user reading the repository or operating on private/offline networks, the tool remains intentionally minimal with zero background services or external dependencies, safely validates all user-supplied IP addresses, handles private networks where public test domains cannot resolve, and provides accurate English and Persian documentation matching the redesigned commands and uninstall flow.

**Why this priority**: Simplicity keeps the tool easy to audit and hard to break, while accurate bilingual documentation ensures users understand every change before running anything.

**Independent Test**: Validate IPv4/IPv6 edge cases, private-network lookup bypass and custom test domain, concurrent mutation protection, and review English and Persian READMEs and detailed guides for 100% alignment with the redesigned tool.

**Acceptance Scenarios**:

1. **Given** a user provides malformed IP addresses, hostnames, or leading-zero IPv4 octets to `dns set`, **When** validation runs, **Then** invalid input is rejected immediately before changing any file or DNS setting, with a clear explanation of the expected format.
2. **Given** a user runs on an isolated or private DNS network that cannot resolve the default public test domain, **When** the user supplies a custom test domain or disables lookup verification explicitly, **Then** the tool honors that choice while noting clearly in output that verification was skipped or checked against the custom domain.
3. **Given** a user reads either the English or Persian README or Linux detailed guide, **When** reviewing installation, command usage, Home-directory file paths, OS changes, local/remote uninstallation, and manual reversion, **Then** every documented command, path, and behavior matches the redesigned tool with zero outdated references.

---

### Edge Cases

- Running the remote installer or remote uninstaller on a non-Linux operating system must be rejected immediately with a clear error message and non-zero exit status, without making any file or DNS changes.
- Running the remote uninstaller when the local `dns` command is missing, corrupted, or outdated must still revert active overrides for all supported DNS managers (`openresolv`, `NetworkManager`, and `systemd-resolved`) and reload/revert them immediately.
- Declining or lacking elevated privileges during `dns on`, `dns off`, or `dns uninstall` (when an active system DNS override exists) must NEVER silently print success; it must report clearly which system reversion/removal could not be completed and exit with failure.
- Running `dns on` when `sudo` clears or overrides the `HOME` environment variable must still locate the invoking user's Home directory safely without falling back to the administrator's Home directory or failing silently.
- Running `dns uninstall` when the user has a custom binary location or custom XDG config location must honor the configured override locations and clean up files there.
- If a DNS manager has changed or stopped since custom DNS was turned on (for example, `NetworkManager` drop-in exists on disk while `NetworkManager` is not running), `dns uninstall` must remove the file, report that the manager could not be reloaded live, and instruct the user clearly on final verification.
- Leftover atomic temporary files from an interrupted write (in either Home config or system manager drop-in folders) must be cleaned up on exit/signal and swept by `dns uninstall`.
- Two concurrent mutating commands run at the same time must not corrupt DNS state or user configuration; the second command must fail cleanly with a clear message.
- Unrelated DNS manager entries, unrelated network configuration drop-ins, and user files outside app-owned paths must NEVER be modified or deleted by install, switch, rollback, or uninstall.
- Running `dns uninstall` when the app is invoked from a Home directory containing spaces or special characters must handle paths safely without word-splitting or deleting unintended files.
- Running `dns status` must remain read-only, require no elevated privileges, and accurately report whether custom DNS is active even when no DNS lookup test is requested.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The tool MUST provide a single primary command (`dns`) with space-separated subcommands: `on`, `off`, `set`, `status`, `presets`, `uninstall`, and `help` (plus `-h`/`--help` on the root command and every subcommand).
- **FR-002**: The installer MUST install only the single `dns` command and MUST NOT create legacy `dnsctl` or hyphenated commands (`dns-on`, `dns-off`, `dns-set`, `dns-status`); the uninstaller MUST still detect and remove any leftover legacy binaries, symlinks, and config files from prior versions.
- **FR-003**: Personal DNS configuration MUST support valid IPv4 and IPv6 addresses (including IPv4-mapped IPv6) as well as optional built-in presets, while rejecting hostnames, malformed addresses, and ambiguous leading-zero IPv4 octets before making any change.
- **FR-004**: Personal DNS configuration MUST store a single saved personal DNS server list per user inside the user's Home directory (managed via `dns set <ip|preset> [ip...]`), without adding multi-profile management complexity.
- **FR-005**: When no personal DNS servers are saved in the user's Home configuration, `dns on` MUST refuse to modify system DNS, MUST NOT fall back to any third-party public preset, and MUST print a clear error message instructing the user to run `dns set <ip>` first.
- **FR-006**: All persistent user configuration files MUST be stored inside each user's own Home directory (respecting standard per-user XDG configuration conventions), MUST NOT be stored in global system configuration directories, and MUST be readable and writable without elevated privileges when custom DNS is inactive.
- **FR-007**: When a mutating command requires elevated privileges to apply changes to the active system DNS manager, it MUST preserve and resolve the invoking user's Home configuration path rather than using the administrator's Home directory.
- **FR-008**: The tool MUST minimize OS modifications strictly to the active DNS manager's supported override mechanism while custom DNS is enabled (`openresolv`, `NetworkManager`, or `systemd-resolved`), MUST NOT create persistent config files in system directories, MUST NOT run background daemons or scheduled tasks, and MUST NOT modify shell startup files.
- **FR-009**: The uninstaller MUST support both local execution and remote one-line download execution (matching the remote installer's `curl`-compatible entry point), MUST enforce Linux-only execution, and MUST clean up temporary download files on exit.
- **FR-010**: Uninstallation MUST revert active DNS overrides across all supported DNS managers AND trigger the active manager to reload/revert immediately, remove all app-owned executables, shortcuts, Home configuration/state files, legacy files from previous versions, temporary staging leftovers, and empty app-owned directories—even when the locally installed `dns` binary is missing, outdated, or corrupted.
- **FR-011**: Uninstallation MUST perform a post-cleanup verification check and report honestly: exit successfully only when all detected app-owned files and active DNS overrides are gone, or else list every remaining item, display clear manual reversion guidance, and exit with a non-zero failure status.
- **FR-012**: Every mutating operation (`install`, `dns set`, `dns on`, `dns off`, `dns uninstall`) MUST transparently display plain-language output listing the actions performed, exact file paths created/updated/deleted, the DNS manager affected, server addresses before and after, and verification/rollback outcomes.
- **FR-013**: Every active DNS change MUST verify name resolution (unless the user explicitly opts out for private/offline networks), support a configurable test domain, and automatically roll back to the exact prior DNS state on apply failure, lookup failure, configuration write failure, or interruption signal.
- **FR-014**: Concurrent mutating DNS operations MUST be safely serialized/blocked so simultaneous invocations cannot leave DNS in an inconsistent state.
- **FR-015**: Unrelated system files, unrelated DNS manager entries, and user files outside app-owned paths MUST NEVER be modified or deleted during install, switch, rollback, or uninstall.
- **FR-016**: Bilingual documentation (English and Persian READMEs and detailed Linux guides) MUST be updated to reflect the redesigned commands, Home-directory storage, complete file-touch inventory, local and remote uninstall instructions, and migration notes from legacy versions.

### Key Entities

- **User DNS Configuration**: Per-user persistent record stored inside the user's Home directory containing the user's single saved personal DNS server list. Isolated per user; never written to global system config folders.
- **Active DNS Override**: Transient system-level entry managed strictly through the active Linux DNS manager (`openresolv`, `NetworkManager`, or `systemd-resolved`) while custom DNS is enabled. Exists only between `dns on` and `dns off` (or `dns uninstall`).
- **Managed Artifact Inventory**: Complete set of paths created or maintained by the app (user executable, optional aliases, user Home config/state directory, active DNS manager entry, transient lock/state markers, and legacy paths from previous versions) used consistently by transparency reporting and post-uninstall verification.
- **Change & Verification Report**: Human-readable summary emitted by install, switch, status, and uninstall operations describing each action taken, affected files/manager, before/after state, rollback status (if triggered), and final verification result.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Users can install, save a personal DNS address, enable it, verify status, disable it, and uninstall in under 2 minutes using only `dns <subcommand>` commands and a single line each for remote install and remote uninstall.
- **SC-002**: 100% of app-owned persistent configuration files reside inside the user's Home directory, with 0 persistent app configuration files written to global system configuration directories.
- **SC-003**: After running uninstall (local or remote, including when the installed executable was deleted beforehand), 100% of app-owned files, legacy artifacts, and active DNS overrides are reverted and verified absent—leaving 0 stale DNS manager overrides active and 0 falsely reported successes when permissions or manager state prevent cleanup.
- **SC-004**: Saving personal DNS servers while custom DNS is inactive completes with 0 administrator privilege prompts and succeeds for 100% of valid IPv4/IPv6 inputs while rejecting 100% of invalid inputs before touching any file or DNS state.
- **SC-005**: 100% of failed activations, failed lookup checks, config write failures, and interrupted runs restore the exact prior DNS state and print an explicit plain-language explanation of the failure and restoration outcome.
- **SC-006**: 100% of install, switch, and uninstall runs print an accurate list of every file path created, modified, or removed and the DNS manager state change performed.
- **SC-007**: Every command, path, and uninstall step in both the English and Persian documentation matches the actual tool behavior with 0 broken links and 0 stale references to replaced commands.

## Assumptions

- Linux remains the only supported operating system; non-Linux systems are rejected cleanly by both the installer and uninstaller.
- Supported Linux DNS managers remain `openresolv`, `NetworkManager`, and `systemd-resolved`, using native system tools with zero external dependencies and no background daemons or services.
- System-wide DNS switching on Linux inherently requires elevated privileges to talk to the active DNS manager; Home-directory-first design eliminates elevated privileges for installation, help, status, preset listing, and saving personal DNS while inactive, but cannot eliminate elevation when changing system-wide DNS routing.
- Existing automated test suites will be updated and expanded to cover the new command structure, Home-directory isolation, remote/local uninstall verification, missing-binary fallback reversion, partial-failure honest reporting, and privilege-preserving Home config lookup.
- Both remote install and remote uninstall entry points will share the same configurable repository base URL pattern for testing and forks.
- No automatic editing of user shell startup files (such as profile or rc files) will be performed; the installer only advises the user clearly if the binary directory is not on their command search path.
- Interactive prompts are avoided in piped remote execution (`curl | bash`) so the flow remains simple, predictable, and safe; transparency is delivered via clear step-by-step output before/during/after changes (an optional preview/dry-run mode can be considered during planning if helpful without adding complexity).
