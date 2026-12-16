# Feature Specification: Fix Uninstaller Cleanup & Document MIT License

**Feature Branch**: `007-fix-audit-findings`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "لطفا همه گزارش های ممیزی کد که در بالا گفته شده را در پروژه fix کنید. برای پروژه یک فایل LICENCE ساختم."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Clean Uninstallation Without Leftover Runtime Files (Priority: P1)

As a user uninstalling `dnsctl` on Linux or Windows 11, I want the uninstaller to cleanly remove all runtime lock/state files and data directories—or clearly warn/elevate if permissions prevent removal—so no stale artifacts remain on the system.

**Why this priority**: Leaving behind runtime lock/state files or silently failing to remove system-wide data directories undermines clean uninstallation.

**Independent Test**: Can be tested on Linux by running `uninstall.sh` when `/run/dnsctl.lock` and `/run/dnsctl.resolved.state` exist and verifying they are removed, and on Windows by verifying `uninstall.ps1` handles `%ProgramData%\dnsctl` removal or reports failures instead of silently ignoring them.

**Acceptance Scenarios**:

1. **Given** `dnsctl` was used on Linux and `/run/dnsctl.lock` (and optionally `/run/dnsctl.resolved.state`) exists, **When** the user runs `linux/uninstall.sh`, **Then** both runtime files are removed cleanly (elevating if needed when `/run` is not user-writable).
2. **Given** `dnsctl` was used on Windows 11 and `%ProgramData%\dnsctl` exists, **When** the user runs `windows/uninstall.ps1`, **Then** `%ProgramData%\dnsctl` is removed if permissions allow, or a clear warning/error is surfaced if elevation was cancelled or deletion failed rather than failing silently.

---

### User Story 2 - Accurate MIT License & Updated Documentation (Priority: P2)

As a user or contributor reviewing the repository, I want the root READMEs and detailed platform guides to accurately reflect the new MIT `LICENSE` file and the updated uninstaller cleanup behavior.

**Why this priority**: Keeps documentation 100% synchronized with the repository after fixing the audit findings.

**Independent Test**: Verify `README.md` and `README.fa.md` link to `LICENSE` (MIT License) and `docs/linux*.md` / `docs/windows*.md` accurately reflect the updated uninstaller behavior.

**Acceptance Scenarios**:

1. **Given** `LICENSE` (MIT License) exists in the repository root, **When** a user views `README.md` or `README.fa.md`, **Then** the License section states MIT License and links to `LICENSE`.
2. **Given** the Linux and Windows uninstallers are updated, **When** a user reads `docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, and `docs/windows.fa.md`, **Then** the file impact tables and uninstall notes match the updated scripts.

---

### Edge Cases

- What happens on Linux `uninstall.sh` if `/run/dnsctl.lock` is currently held or `/run` is read-only without `sudo`? The uninstaller attempts removal gracefully without crashing if the file is absent, and uses `sudo` only when `/run` is not writable and `sudo` is available.
- What happens on Windows `uninstall.ps1` if `%ProgramData%\dnsctl` still exists after `Remove-Item`? The uninstaller emits a clear warning telling the user to remove the folder from an elevated terminal rather than reporting complete removal silently.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Linux uninstaller MUST remove `/run/dnsctl.lock` and `/run/dnsctl.resolved.state` (if present), using privilege elevation when the directory is not user-writable.
- **FR-002**: Windows uninstaller MUST verify whether `%ProgramData%\dnsctl` was successfully removed and emit a clear warning if deletion fails (e.g., due to insufficient privileges or cancelled UAC) instead of silently ignoring errors.
- **FR-003**: Root `README.md` and `README.fa.md` MUST link to `LICENSE` and state that the project is licensed under the MIT License.
- **FR-004**: Detailed guides (`docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, `docs/windows.fa.md`) MUST be updated to reflect the fixed uninstaller behavior.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Linux automated test suite passes 100% including a test verifying `uninstall.sh` removes `/run/dnsctl.lock` and `/run/dnsctl.resolved.state`.
- **SC-002**: `README.md` and `README.fa.md` both link to `LICENSE` (MIT License) and all detailed docs match the updated uninstallers.

## Assumptions

- `LICENSE` in the repository root is the MIT License.
