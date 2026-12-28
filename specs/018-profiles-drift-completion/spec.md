# Feature Specification: Named Profiles, Drift Detection, Version Flag & Bash Completion

**Feature Branch**: `018-profiles-drift-completion`

**Created**: 2026-12-29

**Status**: Draft

**Input**: User description: "Add a few lightweight usability features to the existing 'dns' Linux CLI."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Named DNS Profiles (Priority: P1)

A Linux user saves multiple personal DNS configurations under memorable names—such as `work`, `home`, or `lab`—using `dns set <name> <ip|preset>...`. They can activate any saved profile with `dns on <name>`, list saved profiles, and remove profiles they no longer need. Existing single-config usage (`dns set <ip|preset>...` and `dns on`) continues to work unchanged, and an existing single-server config file is migrated seamlessly without losing data.

**Why this priority**: Profiles are the primary usability win requested and must preserve full backwards compatibility while rejecting invalid names and mistyped IPs.

**Independent Test**:
- Save valid profiles (`work`, `my-lab_2`) with IPv4/IPv6/preset values; reject invalid names (`123abc`, `bad.name`, `bad space`, `cloudflare` clashing with preset) and mistyped IPs (e.g., `dns set 999.1.1.1 8.8.8.8` or `dns set 1.1.1.999` must error, not create a profile).
- Activate a profile with `dns on <name>`, list profiles, remove a profile, and verify existing `SERVERS="..."` config files migrate cleanly with zero data loss.

**Acceptance Scenarios**:

1. **Given** a valid profile name (`^[A-Za-z][A-Za-z0-9_-]*$`) that does not clash with any built-in preset, **When** the user runs `dns set <name> <ip|preset>...`, **Then** the profile is saved inside the user's Home config directory without touching system files.
2. **Given** an invalid profile name (starts with a digit or symbol, contains disallowed characters like `.` or `/`, or matches a built-in preset name), **When** the user runs `dns set <name> <ip>...`, **Then** the command fails with an invalid-input error (`exit 4`) and does not save anything.
3. **Given** the user mistypes an IP address as the first argument (e.g., `dns set 999.1.1.1 1.1.1.1` or `dns set 1.1.1.999` or `dns set 01.1.1.1 8.8.8.8`), **When** the command runs, **Then** it fails with an invalid-IP error (`exit 4`) and does **not** treat the mistyped IP as a profile name.
4. **Given** a profile `work` is saved, **When** the user runs `dns on work`, **Then** those servers are activated and reported.
5. **Given** the user runs `dns profiles` (or `dns profiles list` / `dns profile list`), **When** profiles exist (or none exist), **Then** saved profiles and their servers are listed (or a clear message indicates none are saved).
6. **Given** the user runs `dns profiles rm <name>` (or `dns profile rm <name>`), **When** `<name>` exists, **Then** it is removed; if it does not exist, an error is reported with non-zero exit code.
7. **Given** an existing pre-profile config file containing `SERVERS="10.0.0.2 10.0.0.3"`, **When** the user runs `dns on`, `dns status`, `dns profiles`, or `dns set <name> ...`, **Then** the existing default servers are preserved and remain usable without data loss.

---

### User Story 2 - Read-Only Drift Detection in `dns status` (Priority: P2)

A user enabled custom DNS, and later another program changed the active DNS servers on the system. When the user runs `dns status`, it compares the expected servers from the active `dns` override against the actual active servers on the system, emits a clear warning showing both expected and actual servers, and never modifies anything by itself.

**Why this priority**: Silent drift defeats the user's intent to use their chosen DNS servers; surfacing expected vs actual servers keeps status trustworthy and read-only.

**Independent Test**: Enable custom DNS with expected servers (e.g., `10.10.0.1 10.10.0.2`), change `/etc/resolv.conf` (or mock active server list) to `192.168.1.99`, run `dns status --fast`, and confirm a `[WARN]` line displays both expected and actual servers while leaving all files and DNS settings untouched.

**Acceptance Scenarios**:

1. **Given** custom DNS is `on` and active servers match the expected servers (ignoring ordering differences or local stub filtering), **When** the user runs `dns status`, **Then** no drift warning is shown.
2. **Given** custom DNS is `on` and another program changed the active servers so they differ from the expected servers, **When** the user runs `dns status`, **Then** a `[WARN]` line reports drift and displays both expected and actual servers without modifying any file or DNS setting.
3. **Given** custom DNS is `off`, **When** the user runs `dns status`, **Then** no drift warning is emitted.

---

### User Story 3 - `--version` Flag Matching Release Tag (Priority: P2)

A user runs `dns --version` (or `-V`). It prints the installed version matching the release tag (`v1.0.0`) and exits `0`.

**Why this priority**: Essential for troubleshooting, bug reports, and verifying which release tag is installed.

**Independent Test**: Run `dns --version` and confirm stdout contains `v1.0.0` (matching the default release tag in `install` and `uninstall`) and exits `0`.

**Acceptance Scenarios**:

1. **Given** `dns` is installed, **When** the user runs `dns --version`, **Then** it prints the version matching the release tag (`v1.0.0`) and exits `0`.

---

### User Story 4 - User-Local Bash Tab Completion (Priority: P3)

A user installing `dns` also gets Bash tab completion for commands, options, built-in presets, and saved profile names, installed strictly inside the user's Home directory (`~/.local/share/bash-completion/completions/dns`, honoring `XDG_DATA_HOME`) and removed automatically by `dns uninstall` / `./uninstall`. No shell startup files (`.bashrc`, `.profile`, etc.) are ever edited.

**Why this priority**: Tab completion speeds up daily profile and command switching without touching global `/usr/share` or user rc files.

**Independent Test**: Run `linux/install.sh` in an isolated Home dir, confirm the completion file is installed under `$XDG_DATA_HOME/bash-completion/completions/dns` (default `$HOME/.local/share/bash-completion/completions/dns`), passes `bash -n`, contains completions for commands, options, presets, and dynamic profile names, no rc files were modified, and `dns uninstall` removes the completion file cleanly.

**Acceptance Scenarios**:

1. **Given** the user runs the installer, **When** installation completes, **Then** the Bash completion file is installed inside the user's Home directory (`${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions/dns`) with no edits to shell startup files.
2. **Given** the completion script is sourced in Bash, **When** completing commands, options, presets, or profile names, **Then** it provides completions for all subcommands, flags, presets, and saved profile names.
3. **Given** the user runs uninstall (any entry point), **When** uninstall completes, **Then** the completion file is removed (and empty parent dirs created only if empty—wait: only remove the `dns` completion file itself without disturbing unrelated completion files).

---

### Edge Cases

- What happens when `dns set 10.0.0.1 10.0.0.2` is run (no profile name)? Existing default-config behavior is preserved verbatim.
- What happens when `dns set 999.1.1.1 1.1.1.1` or `dns set 01.1.1.1 8.8.8.8` is run? Because the first token begins with a digit (does not match `^[A-Za-z]`), it is validated as an IP/preset and fails with exit `4`—never saved as a profile.
- What happens when `dns set work` is run with no IP or preset after the profile name? Because `work` is neither a valid IP nor a known preset, it fails with exit `4` (invalid IP/preset or missing servers for profile).
- What happens when `dns set cloudflare 8.8.8.8` is run? Because `cloudflare` clashes with a built-in preset name, it fails with exit `4`.
- What happens when `dns on nonexistent` is run? It fails cleanly with a clear error message and non-zero exit code without prompting `sudo`.
- What happens when `dns profiles rm default` or removing an unknown profile is run? Fails with a clear error message and non-zero exit code.
- What happens when an existing config file contains `SERVERS="10.0.0.2 10.0.0.3"` and the user adds `PROFILE_work="1.1.1.1 1.0.0.1"`? Both `SERVERS` (default) and `PROFILE_work` are preserved safely in the same config file!
- What happens when custom DNS is `on` and active servers have the same IPs in a different order (e.g., expected `1.1.1.1 1.0.0.1`, actual `1.0.0.1 1.1.1.1`)? Treated as matching (no false drift warning).
- What happens when the completion script is installed in remote mode (`install`)? Remote `install` downloads the completion script alongside `install.sh` and `dns` and validates it before running anything—or `dns` / `install.sh` generates it locally so no extra download is needed (generating it cleanly from `linux/bin/dns` or `install.sh` avoids adding a 3rd remote download failure mode!). Let's decide that in `/speckit-plan`.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `dns set <name> <ip|preset>...` MUST save a named profile inside the user's Home config file (`${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dns}/config`) while keeping `dns set <ip|preset>...` working identically as the default configuration.
- **FR-002**: Profile names MUST match `^[A-Za-z][A-Za-z0-9_-]*$` and MUST NOT clash with any built-in preset name (`cloudflare`, `google`, `quad9`). Any invalid or clashing name MUST fail with exit `4` without modifying config.
- **FR-003**: A mistyped IP address (e.g., `999.1.1.1`, `01.1.1.1`, `2001:db8:::1`) MUST produce an error (`exit 4`) and MUST NEVER be created as a profile.
- **FR-004**: `dns on <name>` MUST activate the saved named profile (and refuse cleanly without `sudo` if `<name>` does not exist); `dns on` (no name) MUST continue to activate the default saved servers.
- **FR-005**: `dns profiles` (list) and `dns profiles rm <name>` (remove) MUST let users list and delete saved profiles.
- **FR-006**: Existing config files containing `SERVERS="..."` MUST continue to work and migrate cleanly without data loss when profiles are added, listed, activated, or removed.
- **FR-007**: In `dns status`, when custom DNS is `on` and actual active DNS servers differ from the expected servers configured by `dns`, the tool MUST emit a `[WARN]` line showing both expected and actual servers, and MUST NOT modify any file or DNS setting.
- **FR-008**: `dns --version` (and `-V`) MUST print the installed version matching the release tag (`v1.0.0`) and exit `0`.
- **FR-009**: Installing `dns` MUST install a Bash tab completion script inside the user's Home directory (`${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions/dns`) covering commands, options, built-in presets, and saved profile names, without editing any shell startup files.
- **FR-010**: Uninstalling `dns` (via any entry point) MUST remove the installed Bash completion file without touching unrelated completion files.
- **FR-011**: Tests in `linux/tests/test_dns.sh` MUST cover valid/invalid profile names, mistyped IP rejection, config migration without data loss, drift detection warnings (read-only), `--version`, and completion install/uninstall.
- **FR-012**: Help text, `README.md`, and `README.fa.md` (and Linux docs where relevant) MUST be updated to document profiles, drift warnings, `--version`, and completion.
- **FR-013**: Constraints MUST hold: small, pure Bash, no new mandatory dependencies, user-local only, all code and comments in English.

### Key Entities

- **Default Saved Servers**: `SERVERS="..."` entry in `$CONFIG_FILE` (used by `dns on` with no argument).
- **Named Profile**: `PROFILE_<name>="..."` entry in `$CONFIG_FILE` where `<name>` matches `^[A-Za-z][A-Za-z0-9_-]*$` and is not a preset name.
- **Drift Check**: Read-only comparison in `dns status` between expected override server set and actual active (non-stub) server set.
- **Version String**: `DNS_VERSION="v1.0.0"` matching the release tag used by `install` and `uninstall`.
- **Bash Completion File**: `${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions/dns`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of valid profile names save/list/activate/remove cleanly; 100% of invalid names, preset clashes, and mistyped IPs exit `4` without modifying config.
- **SC-002**: 100% of existing `SERVERS="..."` configs remain intact and usable after adding/removing profiles.
- **SC-003**: 100% of drift scenarios produce a `[WARN]` showing both expected and actual servers with 0 side effects; matching sets produce 0 false warnings.
- **SC-004**: `dns --version` outputs `v1.0.0` (matching the release tag in `install` and `uninstall`) and exits `0`.
- **SC-005**: Bash completion installs only inside the user's Home directory with 0 edits to shell rc files, passes syntax check, and is completely removed on uninstall.
- **SC-006**: 100% of existing and new tests pass with 0 failures.

## Assumptions

- Storing profiles in the same `$CONFIG_FILE` as `PROFILE_<name>="..."` keeps migration zero-friction and preserves existing `SERVERS="..."` untouched in place. Note: bash variable-style keys allow `-` if parsed carefully as key/value lines (not `source`d!).
- The completion file path is `${DNS_COMPLETION_FILE:-${XDG_DATA_HOME:-${INVOKER_HOME}/.local/share}/bash-completion/completions/dns}` so both `install.sh` and `uninstall` respect `XDG_DATA_HOME` and isolated test environments without touching host files.
- Generating the completion script from a `dns completion bash` command (or directly inside `linux/install.sh` by invoking the installed `dns` binary) keeps single-source design and avoids adding any extra file to remote `install` downloads.
- `DNS_VERSION="v1.0.0"` matches `DEFAULT_REF="v1.0.0"` in `install` and `uninstall`.
