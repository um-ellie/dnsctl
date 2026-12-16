# Quickstart Validation Guide: Bilingual Documentation Refresh

**Feature**: `010-bilingual-docs-refresh`

## Validation Checks

1. **Zero source code changes**:
   ```bash
   git status --short
   ```
   Verify only `.md` / `specs/` files are modified; no `.sh`, `.ps1`, `.cmd`, or `install` files are touched.

2. **Internal links & language switchers**:
   Verify every markdown link in `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, and `docs/windows.fa.md` resolves to an existing file.

3. **Root README conciseness**:
   Verify `README.md` and `README.fa.md` are under ~120 lines and cover only: project name, one-line description, key features, requirements, quick install, basic usage, uninstall, links to detailed docs, and license.

4. **Accuracy against code**:
   Verify all CLI commands, flags (`--no-verify`, `--fast`, `-h`/`--help`), exit codes (`1`–`10`), file paths, and OS changes match `linux/bin/dnsctl`, `linux/install.sh`, `linux/uninstall.sh`, `windows/bin/dnsctl.ps1`, `windows/install.ps1`, `windows/uninstall.ps1`, and `install`.
