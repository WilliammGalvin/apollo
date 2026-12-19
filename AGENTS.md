# AGENTS.md

Rules for agents and contributors working on Apollo. The Sun language spec
lives in `docs/sun-language.md`; the overhaul plan (with open decisions Q1–Q15)
lives in `docs/superpowers/plans/2026-12-18-apollo-overhaul.md`.

## Layered architecture

Layers are strict: **drivers → C interface → OCaml/TypeScript APIs → apps**.
Apps must not duplicate FFI, endpoint, or driver logic.

| Layer | Location | Responsibility |
|---|---|---|
| C core | `lib/core` | `apollo_light_t`, connector vtable, status enum, registry. The contract between hardware drivers and all callers; signatures preserved. |
| Drivers | `lib/drivers/{kasa,debug}` | Self-registering connector implementations (`kasa_connector_new`, `debug_connector_new`). New hardware = new driver here; core and callers unchanged. See `lib/drivers/README.md`. |
| OCaml API | `lib/ocaml` (module `Apollo`) | Wraps `libapollo.so` via ctypes/dlopen; status→error translation. Apps never touch ctypes. |
| Go server | `apps/server` | HTTP front-end over the same C API; `:8080`, default device `lighta`. |
| TypeScript API | `lib/typescript` (package `@apollo/typescript`) | Browser-safe HTTP client (`createApolloClient`) over the Go server — browsers cannot call `libapollo.so` directly. |
| Apps | `apps/interpreter` (Sun scene runner), `apps/dashboard` (React+Vite), `apps/lsp` (`sun-lsp`) | Consume the APIs above; share one OCaml Sun frontend (lexer, parser, AST with ranges, semantic checker — `Sun_check`). |
| Editors | `editors/{vscode,nvim}` | Highlighting/LSP client support mirroring `docs/sun-language.md`. |

## Directory map

- `lib/core` — shared C library for light control and connector registration.
- `lib/drivers/kasa` — TP-Link Kasa driver (legacy port 9999 behaviour only).
- `lib/drivers/debug` — debug driver that prints commands instead of sending them.
- `lib/ocaml` — reusable OCaml API (`Apollo` module) over `libapollo.so`.
- `apps/server` — Go HTTP server (`/api/on`, `/api/off`, `/api/brightness`,
  `/api/hsv`, `/api/temp`).
- `apps/interpreter` — OCaml Sun interpreter (CLI `sun <file.sun>`; finite
  debug examples under `apps/interpreter/examples/`).
- `apps/lsp` — `sun-lsp` language server (stdio JSON-RPC).
- `lib/typescript` — `@apollo/typescript` HTTP client library
  (`createApolloClient`, `ApolloError`).
- `apps/dashboard` — React+Vite dashboard consuming `@apollo/typescript`
  (replaces the deleted Next.js `web/` app).
- `editors/{vscode,nvim}` — Sun highlighting and LSP clients.
- `apps/docs` — Docusaurus documentation site (`@apollo/docs`); authored
  presentation pages in `apps/docs/docs`, canonical Sun spec served verbatim
  via the `spec` docs instance at `/spec/sun-language`.
- `docs/sun-language.md` — canonical Sun spec (token table, grammar, ranges, semantics).
- `docs/superpowers/plans/` — overhaul plan and its open decisions.

The overhaul directory moves and the Sun `#`/`main:` → `@`/`start:` syntax
change have landed (plan Tasks 1–11); there is no migration in progress.
Post-v1 items (named scenes, fades, `sun --check`, composite durations,
parallel blocks, scheduling/REPL) are listed in the plan and need a spec
amendment first.

## Build / run commands

Prerequisites (keep in sync with `README.md`): CMake 3.20+, a C compiler
toolchain, Go 1.22+, OCaml with `dune` and `menhir` (put the opam switch on
`PATH`, e.g. `eval $(opam env --switch=apollo)`), Node.js 20+ and npm.

```bash
make build    # CMake C libraries + dune build (interpreter + sun-lsp)
make test     # build + `dune test` + Go tests + TypeScript client tests
make run      # run the finite debug-driver Sun example (never loop inf:)
make server   # Go HTTP API on :8080 (default device: lighta)
make clean    # remove build/ and clean interpreter artifacts
```

The dune project root is the repo root (`dune-project`); `npm install` at the
repo root installs the `@apollo/typescript`, `@apollo/dashboard`, and
`@apollo/docs` workspaces.

## Recorded decisions

- **Q12 (npm integration, Task 9):** root npm **workspaces** (`package.json`
  `workspaces: ["apps/dashboard", "lib/typescript"]`), not `file:` deps. The
  library package is `@apollo/typescript`; the dashboard is
  `@apollo/dashboard`. Run `npm install` at the repo root; then
  `npm test -w @apollo/typescript` and `npm run build -w @apollo/dashboard`
  (the dashboard build/dev scripts build the library first).
- **Q13 (dashboard API URL, Task 9):** `VITE_APOLLO_API_URL` when set,
  otherwise `http://localhost:8080/api`.
- **Documentation site (Docusaurus plan, Tasks 1–4):** the site lives at
  `apps/docs` as the root npm workspace `@apollo/docs` (placement D1, following
  the Q12 workspace pattern — not a top-level `website/`). Content sourcing:
  authored presentation pages live in `apps/docs/docs`; the canonical
  `docs/sun-language.md` is served verbatim via the second `spec` docs
  instance at `/spec/sun-language` (D3) and is never forked into the site.
  React-peer outcome (Task 1): `@docusaurus/core`/`@docusaurus/preset-classic`
  3.10.2 resolved cleanly at the root install against the dashboard's React 19
  (`react`/`react-dom` `^19.2.3`, peers `^18||^19`), so the separate-lockfile
  fallback was not taken. The optional `make docs` target is chosen and runs
  `npm run build -w @apollo/docs`; the docs build is deliberately not added to
  `make test`.
- **Task 12 (release readiness, no tag):** all packages versioned `0.1.0`.
  No CI workflow was created — CI is only added with owner approval. The Go
  module path in `apps/server/go.mod` is unchanged pending the deliberate
  Q12 reconciliation below. Release-artifact checklist lives in
  `CHANGELOG.md`.

## Testing rules

- **No physical bulb may be required by any automated check.** Tests use the
  debug driver and near-zero waits (`wait 0s` / `500ms`).
- Never run `loop inf:` examples in automated tests.
- A Sun program with an unknown colour/device or an out-of-range literal must
  fail in the shared checker before any device is contacted.
- HTTP callers passing missing/garbage numeric params must receive `400`,
  never a command with value 0 (enforced since Task 7; `502` on native
  failure, `404` on unknown device).
- `make build` must stay green at every stage boundary once the OCaml
  toolchain is present; do not mark a stage done on C/Go-only evidence.

## Ask before changing (open decisions)

Do not silently decide any of Q1–Q15 from the overhaul plan. In particular:
Q1 colour-temperature range, Q2 RGB→HSV rounding, Q3 identifier case, Q4 tabs,
Q5 string escapes, Q6 `main:` alias, Q7 duration limits, Q8 group partial
failure, Q9 unknown-driver validation, Q10 config evolution, Q11 CLI naming /
`--check`, the Go module path part of Q12 (`apps/server/go.mod` currently
says `github.com/william/apollo-server` while the git remote is
`github.com/williammgalvin/apollo` — reconcile deliberately, updating every
import, not by silently renaming), Q15 HTTP validation
status codes (`400`/`502` implemented in Task 7).

## Metadata debt

- License holder: MIT `LICENSE.md` names William Galvin (2026), per repo
  hints (`lib/core/src/apollo.c`: "Developed by William Galvin"; git remote).
- `interpreter.opam` is generated from `dune-project`; edit `dune-project`
  and regenerate with `dune build` rather than hand-editing the `.opam`.
