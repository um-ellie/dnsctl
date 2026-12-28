# Quickstart Validation Guide: Profiles, Drift, Version & Completion

**Feature**: `018-profiles-drift-completion`
**Date**: 2026-12-29

## Run Validation

```bash
bash -n install uninstall linux/install.sh linux/uninstall.sh linux/bin/dns linux/tests/test_dns.sh
bash linux/tests/test_dns.sh
```

**Expected**:
- All existing and new tests pass with 0 failures.
- `dns --version` outputs `dns v1.0.0`.
- Mistyped IPs (`999.1.1.1`, `01.1.1.1`, etc.) exit `4` without creating profiles.
- Existing `SERVERS="..."` configs migrate cleanly without data loss.
- Drift warning prints both expected and actual servers in read-only mode.
- Bash completion installs under `$XDG_DATA_HOME/bash-completion/completions/dns` (default `~/.local/share/bash-completion/completions/dns`) and is removed by uninstall.
