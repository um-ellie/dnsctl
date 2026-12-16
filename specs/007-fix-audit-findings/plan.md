# Implementation Plan: Fix Uninstaller Cleanup & Document MIT License

**Branch**: `007-fix-audit-findings` | **Date**: 2026-12-16 | **Spec**: [spec.md](file:///home/ellie/Documents/Projects/dnsctl/specs/007-fix-audit-findings/spec.md)

## Summary

Fix the three audit findings identified during documentation review: clean up `/run/dnsctl.lock` and `/run/dnsctl.resolved.state` in `linux/uninstall.sh` (with automated test coverage), surface a clear warning in `windows/uninstall.ps1` if `%ProgramData%\dnsctl` cannot be removed, and update `README.md`, `README.fa.md`, and `docs/*.md` to document the MIT `LICENSE` and updated uninstaller behavior.

## Technical Context

**Language/Version**: Bash (Linux), PowerShell 5.1+ (Windows 11), Markdown (Docs)
**Testing**: `linux/tests/test_dnsctl.sh`, `windows/tests/test_dnsctl.ps1`
**Target Platform**: Linux & Windows 11

## Constitution Check

No constitution violations.

## Project Structure

```text
linux/uninstall.sh          # Remove /run/dnsctl.lock and /run/dnsctl.resolved.state via helper
linux/tests/test_dnsctl.sh  # Add uninstall runtime-file cleanup assertions
windows/uninstall.ps1       # Warn clearly if %ProgramData%\dnsctl remains after removal attempt
README.md, README.fa.md     # Link LICENSE (MIT License)
docs/linux*.md, docs/windows*.md  # Sync uninstaller cleanup notes
```
