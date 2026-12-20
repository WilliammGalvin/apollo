# Changelog

All notable changes to Apollo are recorded here. Format follows
[Keep a Changelog](https://keepachangelog.com/) loosely. The first release
is `1.0.0-beta.1` (2026-12-19); package versions match it, except the
VS Code extension, which uses numeric `1.0.0`.

## Unreleased

### Removed

- Go HTTP server (`apps/server`), React dashboard (`apps/dashboard`),
  and TypeScript client (`lib/typescript`), with their Makefile, CI,
  and npm wiring (`make server`, Go/TypeScript test steps, root
  `vercel.json`). Decisions Q12/Q13/Q15 are superseded; see
  `docs/superpowers/specs/2026-12-20-apollo-driver-platform-design.md`.

### Changed

- Documentation site: the authored pages and the Sun spec now live in one
  tree in `docs/` and are served by a single docs instance under `/docs/`
  (spec at `/docs/sun-language`, replacing `/spec/sun-language`; the old
  URL redirects). Page copy was rewritten: provenance disclaimers,
  "go deeper" boilerplate, and inline decision labels were removed, and
  terminology was unified. The spec keeps the same grammar, ranges, and
  Q1–Q15 decisions.
- Owner decisions Q1–Q15 settled (2026-12-19), recorded in the Sun spec:
  colour temperature is now enforced as 1800–10000 in the Sun checker,
  the Go server (`400` outside the range), the TypeScript client, and the
  dashboard. Sun strings support backslash escapes (`\"`, `\\`, `\n`,
  `\t`, `\r`) and are single-line; tabs indent Python-style (tabsize 8);
  unrecognized characters are lexer errors instead of being skipped (no
  negative literals); overflowing integer/duration literals are rejected.
- The Sun grammar in `docs/sun-language.md` is now a two-level formal
  grammar (lexical + EBNF syntactic) with explicit static constraints.
- Documentation/code highlighting: Prism is configured explicitly
  (GitHub light / Dracula dark) and code canvases match the paper theme.

### Fixed

- Dashboard: 44px control targets, 16px inputs, inline temperature
  validation, recovery-oriented error messages, dark-scheme support.

## [1.0.0-beta.1] - 2026-12-19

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
  `apps/interpreter/examples/`, and parser/colour tests. The old
  `scripts/main.sun` sample is migrated to the new syntax (still an
  infinite Kasa loop — manual use only, never in automated tests).
- Source ranges, AST v2, and the shared semantic checker `Sun_check`
  (plan Task 3), serving both the interpreter and `sun-lsp`.
- Reusable OCaml API library `lib/ocaml` (module `Apollo`, plan Task 5).
- `sun-lsp` language server (`apps/lsp`, plan Tasks 10–11): diagnostics,
  hover, completion, definition, and document symbols over stdio JSON-RPC,
  with VS Code and Neovim editor clients in `editors/`.
- Sun syntax highlighting for VS Code and Neovim (`editors/`, plan Task 2).
- TypeScript API library `@apollo/typescript` (`lib/typescript`, plan
  Task 9) and the React+Vite dashboard in `apps/dashboard`.
- `make test` aggregating the C build, `dune test`, the Go server tests,
  and the TypeScript client tests.
- Docusaurus documentation site (`@apollo/docs` in `apps/docs`, plan
  `docs/superpowers/plans/2026-12-19-docusaurus-site.md`): authored
  presentation pages for learners and users, with the canonical Sun spec
  (`docs/sun-language.md`) served verbatim at `/spec/sun-language`.

### Changed

- Package metadata: replaced the original placeholder `dune-project` /
  `interpreter.opam` values with the real source URL, description, MIT
  license, and authors/maintainers.
- **Sun syntax migration (breaking):** `#device`/`#color`/`main:` are
  replaced by `@device`/`@color`/`@group` and `start:` (plan Tasks 3–4).
  The old tokens are no longer accepted.
- Drivers moved from `lib/connectors/{kasa,debug}` to
  `lib/drivers/{kasa,debug}` (plan Task 6); the C core now propagates
  driver `build_*` failures instead of ignoring them.
- Go server moved from `server/` to `apps/server` (plan Task 7) and now
  enforces the HTTP validation contract: `400` on
  missing/non-integer/out-of-range numeric params, `404` on unknown
  device, `502` on native device-command failure. The
  `APOLLO_SERVER_DRIVER=debug` override enables hardware-free testing.
- Interpreter moved from `interpreter/` to `apps/interpreter` (plan
  Task 8); the dune project root is now the repo root.
- Versions: root npm workspace, `@apollo/typescript`, `@apollo/dashboard`,
  `@apollo/docs`, and the opam package are `1.0.0-beta.1`; the VS Code
  extension is `1.0.0` (its manifest requires a numeric version).
- Docusaurus documentation site (`apps/docs`, `@apollo/docs`): authored
  presentation pages plus the canonical Sun spec served verbatim at
  `/spec/sun-language` (Docusaurus plan Tasks 1–4).
- CI workflow (`.github/workflows/ci.yml`) covering the C build, Go, OCaml,
  and Node test/build suites, added for the beta release.
- Go module path reconciled to `github.com/williammgalvin/apollo/apps/server`
  (plan Q12).

### Removed

- The Next.js `web/` app, replaced by the React+Vite dashboard in
  `apps/dashboard` (plan Task 9).

## Release checklist

Status for `1.0.0-beta.1` (tag cut at owner direction for the beta release):

- [x] Owner approval to tag and publish the beta release.
- [x] `Unreleased` content moved into the dated `1.0.0-beta.1` section above.
- [x] GitHub source archive attached automatically for the tag.
- [x] Built artifacts attached to the GitHub prerelease:
  - `libapollo.so` (and the `lib/core`/`lib/drivers/{kasa,debug}` libraries)
    from `make build`;
  - the interpreter binary (`sun`, from `apps/interpreter/bin`);
  - the `sun-lsp` binary (from `apps/lsp/bin`);
  - the dashboard `dist/` (`npm run build -w @apollo/dashboard`);
  - the documentation site build (`npm run build -w @apollo/docs`).
- [x] VS Code `.vsix`: **not included** in beta.1 (packaging deferred; the
      extension source ships in the repo and builds with `tsc`).
- [x] CI (`.github/workflows/ci.yml`) added and green on the release commit.
- [x] Go module path reconciled to
      `github.com/williammgalvin/apollo/apps/server` (plan Q12); no other
      module referenced the old path.
