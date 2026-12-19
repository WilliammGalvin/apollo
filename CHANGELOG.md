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

### Changed

- Package metadata: replaced placeholder `dune-project`/`interpreter.opam`
  values (`username/reponame`, "Author Name", "A short synopsis") with the real
  source URL, description, MIT license, and authors/maintainers.
- **Sun syntax migration (planned, breaking):** `#device`/`#color`/`main:`
  are replaced by `@device`/`@color`/`@group` and `start:` (Task 3–4 of the
  overhaul plan). Current committed scripts/grammar still use the old syntax
  until that migration lands.
