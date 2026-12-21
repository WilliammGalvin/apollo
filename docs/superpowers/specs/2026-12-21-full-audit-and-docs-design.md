# Full Audit, Fixes, and Documentation Rewrite — Design

**Date:** 2026-12-21
**Status:** Approved by owner direction (2026-12-21): comprehensive audit and
fix; documentation rewritten as though the current driver-platform
architecture had existed from the start, with no change/migration framing
in the documentation.

## Intent

Audit the whole application on `develop`, fix every confirmed defect, and
bring all public- and contributor-facing documentation to the highest
quality: accurate against the shipped code, internally consistent, and
written as a timeless description of the system as it is.

## Goals

- Evidence-based audit of every layer: C core (`lib/core`), drivers
  (`lib/drivers/{kasa,debug,simulated_plug}`), OCaml API (`lib/ocaml`),
  Sun frontend + checker + eval + CLI (`apps/interpreter`), LSP
  (`apps/lsp`), editors, build/CI/install (`CMakeLists.txt`, `Makefile`,
  `.github/workflows/ci.yml`), and documentation.
- Fix all confirmed defects found. Behaviour changes only where a defect
  is proven by reproduction or by contradiction with `docs/sun-language.md`;
  the plugin ABI v1 (`apollo/driver.h`) stays frozen.
- Rewrite public docs (`README.md`, `docs/*.md` site pages, Sun spec
  presentation) and private docs (`AGENTS.md`, `docs/drivers-and-c-interface.md`,
  `CHANGELOG.md` Unreleased section, driver READMEs, design-spec status
  headers) to describe the current system directly — no "formerly",
  "removed", "now", or migration narratives in prose. Historical records
  that are inherently chronological (dated changelog entries for shipped
  releases, dated specs/plans) stay factual and untouched in substance.
- `make test` (ctest + dune test) green at the end; no physical bulb in
  any check.

## Non-goals

- New features, ABI changes, or Sun grammar changes beyond fixing
  contradictions between code and the canonical spec.
- Signing/sandboxing plugins, discovery beyond the shipped drivers,
  sensors/events/automations.
- Rewriting dated historical specs/plans in `docs/superpowers/` (they are
  records); only their misleading status headers may be corrected.

## Constraints

- Layers stay strict: drivers → C interface → OCaml API → apps.
- No physical bulb required by any automated check; debug/simulated
  drivers only.
- Sun spec (`docs/sun-language.md`) remains canonical; code and docs are
  brought to it, not the reverse (except factual corrections).

## Approaches considered

1. **Comprehensive audit + fix + timeless doc rewrite (chosen).** Parallel
   per-layer audit, reproduced findings fixed with tests, docs rewritten
   against verified behaviour. Highest quality; largest diff.
2. Report-first, fix on approval. Safer but two rounds; rejected — owner
   directed fix-it scope.
3. Conservative docs-only pass. Rejected — leaves confirmed code defects
   (e.g. stale build/CLI behaviour) in place.

## How (builder's plan, detailed in the writing-plans step)

1. Baseline: `make build`/`make test` on clean `develop`; record failures.
2. Parallel audit agents per layer, each returning ranked findings with
   file:line evidence.
3. Triage: reproduce each candidate finding before fixing
   (systematic-debugging); fix with regression tests (TDD where a test
   harness exists).
4. Documentation rewrite against the verified behaviour
   (technical-documentation): README, site pages, `AGENTS.md`,
   drivers-and-c-interface, CHANGELOG Unreleased, spec/plan status headers.
5. Verification: full `make test`, docs build (`npm run build -w @apollo/docs`),
   `git diff` review for change-framing language in docs.

## Decisions recorded

- Documentation presents the driver-platform architecture as the system,
  with no delta/migration narrative (owner, 2026-12-21).
- Plugin ABI v1 frozen; fixes must not break `apollo/driver.h` numerics
  or struct layout.
