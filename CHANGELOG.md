# Changelog

All notable changes to Apollo are recorded here. Format follows
[Keep a Changelog](https://keepachangelog.com/) loosely. The first release
is `1.0.0-beta.1` (2026-12-19); package versions match it, except the
VS Code extension, which uses numeric `1.0.0`.

## Unreleased

### Added

- Driver platform: external drivers are plugins — a `driver.sun`
  manifest plus a shared library exporting `apollo_driver_entry`
  (plugin ABI v1, `lib/core/include/apollo/driver.h`). The core loads
  plugins with `dlopen` into a per-instance registry, validates every
  invocation against the descriptor's capability ranges, and the
  bundled Kasa, debug, and simulated-plug drivers ship as plugin
  packages. See `docs/superpowers/specs/2026-12-20-apollo-driver-platform-design.md`.
- One CLI, `apollo`: `apollo run <file.sun>`, `apollo plugins
  list|verify`, and `apollo devices add|list|show|discover`. Devices
  are registered once in `~/.config/apollo/devices.sun` and named in
  scenes; `apollo plugins verify` statically checks manifests and
  probes each plugin in a subprocess (`apollo-plugin-probe`).
- C job scheduler in the core: per-device FIFO serialization,
  round-robin fairness, settle gates, threading lanes, and
  cancellation; Sun gains `parallel:` fork-join blocks. SIGINT
  cancels queued jobs, awaits running ones, and exits 130.
- Device declarations: `@device NAME` (registered) and
  `@device NAME using "driver" [address|id ...] [port N] [settle D]`
  (inline), with endpoint kinds and capability ranges checked against
  each driver's manifest.
- Installed layout: `bin/apollo`, `bin/sun-lsp`,
  `libexec/apollo/apollo-plugin-probe`, SDK headers, and bundled
  plugins under `share/apollo/plugins/`.
- C test suites for the core, scheduler, and probe fixtures
  (`ctest`), run by `make test` before the OCaml suites.

### Changed

- Documentation site: the authored pages and the Sun spec live in one
  tree in `docs/` and are served by a single docs instance under
  `/docs/` (spec at `/docs/sun-language`; `/spec/sun-language`
  redirects). Owner decisions Q1–Q15 are recorded in the Sun spec.
- Sun strings support backslash escapes (`\"`, `\\`, `\n`, `\t`,
  `\r`) and are single-line; tabs indent Python-style (tabsize 8);
  unrecognized characters are lexer errors; overflowing
  integer/duration literals are rejected. The Sun grammar in
  `docs/sun-language.md` is a two-level formal grammar (lexical +
  EBNF syntactic) with explicit static constraints.
- Documentation/code highlighting: Prism is configured explicitly
  (GitHub light / Dracula dark) and code canvases match the paper theme.

### Fixed

- Scheduler cancellation lifetime (serializing `cancel_all` against
  `job_cancel`), loader/probe validation of hostile descriptors,
  Kasa transport timeouts and length-prefix bounds, LSP handling of
  `parallel:` in hover/definition, and the installed-tree rpaths so
  `apollo`, `sun-lsp`, and the probe run from a clean prefix.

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
