# AGENTS.md

Rules for agents and contributors working on Apollo. The Sun language spec
lives in `docs/sun-language.md`; the overhaul plan (with open decisions Q1–Q15)
lives in `docs/superpowers/plans/2026-12-18-apollo-overhaul.md`.

## Layered architecture (target)

Layers are strict: **drivers → C interface → OCaml/TypeScript APIs → apps**.
Apps must not duplicate FFI, endpoint, or driver logic.

| Layer | Location (target) | Responsibility |
|---|---|---|
| C core | `lib/core` | `apollo_light_t`, connector vtable, status enum, registry. The contract between hardware drivers and all callers; signatures preserved. |
| Drivers | `lib/drivers/{kasa,debug}` | Self-registering connector implementations (`kasa_connector_new`, `debug_connector_new`). New hardware = new driver here; core and callers unchanged. Currently still under `lib/connectors/` until the rename task lands. |
| OCaml API | `lib/ocaml` (module `Apollo`) | Wraps `libapollo.so` via ctypes/dlopen; status→error translation. Apps never touch ctypes. |
| Go server | `apps/server` (currently `server/`) | HTTP front-end over the same C API; `:8080`, default device `lighta`. |
| TypeScript API | `lib/typescript` (package `@apollo/typescript`) | Browser-safe HTTP client (`createApolloClient`) over the Go server — browsers cannot call `libapollo.so` directly. |
| Apps | `apps/interpreter` (Sun scene runner), `apps/dashboard` (React+Vite), `apps/lsp` (`sun-lsp`) | Consume the APIs above; share one OCaml Sun frontend (lexer, parser, AST with ranges, semantic checker — `Sun_check`). |
| Editors | `editors/{vscode,nvim}` | Highlighting/LSP client support mirroring `docs/sun-language.md`. |

## Directory map (current tree)

- `lib/core` — shared C library for light control and connector registration.
- `lib/connectors/kasa` — TP-Link Kasa connector (legacy port 9999 behaviour only).
- `lib/connectors/debug` — debug connector that prints commands instead of sending them.
- `server` — Go HTTP server (`/api/on`, `/api/off`, `/api/brightness`, `/api/hsv`, `/api/temp`).
- `interpreter` — OCaml interpreter for the Sun script language (`scripts/main.sun`).
- `lib/typescript` — `@apollo/typescript` HTTP client library (`createApolloClient`, `ApolloError`).
- `apps/dashboard` — React+Vite dashboard consuming `@apollo/typescript` (replaces the deleted Next.js `web/` app).
- `docs/sun-language.md` — canonical Sun spec (token table, grammar, ranges, semantics).
- `docs/superpowers/plans/` — overhaul plan and its open decisions.

Migration is in progress: directory moves (`apps/`, `lib/drivers`, `lib/ocaml`,
`lib/typescript`) and the Sun `#`/`main:` → `@`/`start:` syntax change land in
their own planned tasks. Do not do renames piecemeal outside those tasks.

## Build / run commands

Prerequisites (keep in sync with `README.md`): CMake 3.20+, a C compiler
toolchain, Go 1.22+, OCaml with `dune` and `menhir`, Node.js 20+ and npm.

```bash
make build    # CMake C libraries + `dune build` in interpreter/
make run      # run the interpreter demo (interpreter/scripts/main.sun)
make server   # Go HTTP API on :8080 (default device: lighta)
make clean    # remove build/ and clean interpreter artifacts
```

## Recorded decisions

- **Q12 (npm integration, Task 9):** root npm **workspaces** (`package.json`
  `workspaces: ["apps/dashboard", "lib/typescript"]`), not `file:` deps. The
  library package is `@apollo/typescript`; the dashboard is
  `@apollo/dashboard`. Run `npm install` at the repo root; then
  `npm test -w @apollo/typescript` and `npm run build -w @apollo/dashboard`
  (the dashboard build/dev scripts build the library first).
- **Q13 (dashboard API URL, Task 9):** `VITE_APOLLO_API_URL` when set,
  otherwise `http://localhost:8080/api`.

## Testing rules

- **No physical bulb may be required by any automated check.** Tests use the
  debug driver and near-zero waits (`wait 0s` / `500ms`).
- Never run `loop inf:` examples in automated tests.
- A Sun program with an unknown colour/device or an out-of-range literal must
  fail in the shared checker before any device is contacted.
- HTTP callers passing missing/garbage numeric params must receive `400`,
  never a command with value 0 (once the validation task lands).
- `make build` must stay green at every stage boundary once the OCaml
  toolchain is present; do not mark a stage done on C/Go-only evidence.

## Ask before changing (open decisions)

Do not silently decide any of Q1–Q15 from the overhaul plan. In particular:
Q1 colour-temperature range, Q2 RGB→HSV rounding, Q3 identifier case, Q4 tabs,
Q5 string escapes, Q6 `main:` alias, Q7 duration limits, Q8 group partial
failure, Q9 unknown-driver validation, Q10 config evolution, Q11 CLI naming /
`--check`, the Go module path part of Q12 (`server/go.mod` currently
says `github.com/william/apollo-server` while the git remote is
`github.com/williammgalvin/apollo` — reconcile deliberately, updating every
import, not by silently renaming), Q15 HTTP validation
status codes (`400`/`502` proposed).

## Metadata debt

- License holder: MIT `LICENSE.md` names William Galvin (2026), per repo
  hints (`lib/core/src/apollo.c`: "Developed by William Galvin"; git remote).
