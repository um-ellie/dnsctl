# Quickstart Validation Guide: Bilingual Documentation Suite

**Feature**: `006-bilingual-readme-docs` | **Date**: 2026-12-16

## Validation Checks

1. **Verify Documentation-Only Diff**:
   ```bash
   git status --short
   ```
   Expected: Only `README.md`, `README.fa.md`, `docs/*.md`, and `specs/006-bilingual-readme-docs/*` are modified/added; zero changes to `linux/`, `windows/`, or `install`.

2. **Verify All Internal Links & Language Switchers**:
   Confirm every link in `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, and `docs/windows.fa.md` points to an existing relative path.

3. **Verify Root README Length**:
   ```bash
   wc -w README.md README.fa.md
   ```
   Expected: Concise (~2-minute read, roughly 300–550 words each).
