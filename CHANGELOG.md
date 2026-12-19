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
  the VS Code extension, and the opam package are all `0.1.0`.

### Removed

- The Next.js `web/` app, replaced by the React+Vite dashboard in
  `apps/dashboard` (plan Task 9).

## Release checklist

Nothing below has been done yet; a tag is cut only with owner approval.

- [ ] Owner approval to tag `v0.1.0` and publish.
- [ ] Move the `Unreleased` section above into a `0.1.0` section dated at
      tag time.
- [ ] GitHub source archive for the tag.
- [ ] Built artifacts attached to the release:
  - `libapollo.so` (and the `lib/core`/`lib/drivers/{kasa,debug}` libraries)
    from `make build`;
  - the interpreter binary (`sun`, from `apps/interpreter/bin`);
  - the `sun-lsp` binary (from `apps/lsp/bin`);
  - the dashboard `dist/` (`npm run build -w @apollo/dashboard`).
- [ ] VS Code `.vsix` for `editors/vscode` — only if packaging is chosen.
- [ ] CI (`.github/workflows/ci.yml`): **not created** — add only with
      owner approval; no CI infrastructure is invented silently.
- [ ] Go module path: `apps/server/go.mod` still says
      `github.com/william/apollo-server` while the remote is
      `github.com/williammgalvin/apollo` (plan Q12). Reconcile
      deliberately, updating every import, before tagging.
