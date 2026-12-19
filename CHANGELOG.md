# Changelog

All notable changes to Apollo are recorded here. Format follows
[Keep a Changelog](https://keepachangelog.com/) loosely; versions start at
`0.1.0` with the first release tag.

## Unreleased

### Added

- Overhaul plan: `docs/superpowers/plans/2026-12-18-apollo-overhaul.md`
  (layered drivers → C core → OCaml/TypeScript APIs → apps restructure).
- Canonical Sun language spec: `docs/sun-language.md` (token table, grammar,
  validation ranges, execution semantics, non-goals).
- Root `AGENTS.md` contributor/agent rules and `LICENSE.md` (MIT,
  © 2026 William Galvin).
- This changelog.
- Sun v1 grammar and scene-runner evaluator (plan Task 4): `@device`/
  `@color`/`@group` declarations, `start:` entry (no `main:` alias),
  named colours converted RGB→HSV at command time, flat groups,
  finite/`inf` loops, millisecond durations (`ms`/`s`/`m`), CLI
  `sun <file.sun>` (usage exit 2; checker/parse errors exit 1 before
  any device is contacted), finite debug examples under
  `interpreter/examples/`, and parser/colour tests. The old
  `scripts/main.sun` sample is migrated to the new syntax (still an
  infinite Kasa loop — manual use only, never in automated tests).

### Changed

- Package metadata: replaced placeholder `dune-project`/`interpreter.opam`
  values (`username/reponame`, "Author Name", "A short synopsis") with the real
  source URL, description, MIT license, and authors/maintainers.
- **Sun syntax migration (planned, breaking):** `#device`/`#color`/`main:`
  are replaced by `@device`/`@color`/`@group` and `start:` (Task 3–4 of the
  overhaul plan). Current committed scripts/grammar still use the old syntax
  until that migration lands.
