# Implementation Plan: Bilingual Documentation Refresh

**Branch**: `010-bilingual-docs-refresh` | **Date**: 2026-12-16 | **Spec**: [spec.md](file:///home/ellie/Documents/Projects/dnsctl/specs/010-bilingual-docs-refresh/spec.md)

**Input**: Feature specification from `/specs/010-bilingual-docs-refresh/spec.md`

## Summary

Rewrite and reorganize all English and Persian documentation (`README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, `docs/windows.fa.md`) so they are 100% symmetric, concise at the root, exhaustive and transparent in `docs/`, and strictly derived from the current source code—with zero changes to source code.

## Technical Context

**Language/Version**: Markdown (GitHub Flavored Markdown with RTL support for Persian)  
**Primary Dependencies**: None  
**Storage**: N/A (documentation files only)  
**Testing**: Link verification, line-count check, `git diff` scope verification, and manual cross-check against source code  
**Target Platform**: GitHub repository viewer (English LTR + Persian RTL)  
**Project Type**: Documentation  
**Performance Goals**: Root README readable in ~2 minutes  
**Constraints**: Documentation-only (no source code changes); report code-vs-docs mismatches; English-only commands, paths, and code-block comments  
**Scale/Scope**: 6 Markdown files (`README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, `docs/windows.fa.md`)

## Constitution Check

`.specify/memory/constitution.md` is an unfilled template; no project-specific constitution gates restrict this plan.

## Project Structure

### Documentation (this feature)

```text
specs/010-bilingual-docs-refresh/
├── plan.md              # This file
├── research.md          # Code-vs-docs mismatch audit
├── quickstart.md        # Validation checklist
└── tasks.md             # Phase 2 output (/speckit-tasks)
```

### Target Documentation Files (repository root)

```text
README.md                # English root landing page
README.fa.md             # Persian root landing page
docs/
├── linux.md             # English Linux detailed guide
├── linux.fa.md          # Persian Linux detailed guide
├── windows.md           # English Windows 11 detailed guide
└── windows.fa.md        # Persian Windows 11 detailed guide
```

**Structure Decision**: Update the 6 existing bilingual documentation files in place while keeping all source code untouched.

## Complexity Tracking

No constitution violations.
