# Documentation Structure Contract

**Feature**: `006-bilingual-readme-docs` | **Date**: 2026-12-16

## File Matrix

| English File | Persian Counterpart | Scope |
|---|---|---|
| `README.md` | `README.fa.md` | Concise ~2-min GitHub landing page |
| `docs/linux.md` | `docs/linux.fa.md` | Detailed Linux behavior, files, OS impact, persistence, troubleshooting |
| `docs/windows.md` | `docs/windows.fa.md` | Detailed Windows 11 behavior, files, OS impact, persistence, troubleshooting |

## Parity Rules

1. Every `.md` file has an exact `.fa.md` counterpart with identical section headings (translated) and identical technical facts.
2. Line 1 of every file is the language switcher pointing to its counterpart.
3. All code blocks, CLI commands, file paths, and inline code comments are in English.
4. Zero source code (`linux/bin/*`, `windows/bin/*`, `install*`, `uninstall*`, `tests/*`) is modified.
