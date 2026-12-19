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
| TypeScript API | `lib/typescript` | Browser-safe HTTP client (`createApolloClient`) over the Go server — browsers cannot call `libapollo.so` directly. |
| Apps | `apps/interpreter` (Sun scene runner), `apps/dashboard` (React+Vite; currently Next.js `web/`), `apps/lsp` (`sun-lsp`) | Consume the APIs above; share one OCaml Sun frontend (lexer, parser, AST with ranges, semantic checker — `Sun_check`). |
| Editors | `editors/{vscode,nvim}` | Highlighting/LSP client support mirroring `docs/sun-language.md`. |

## Directory map (current tree)

- `lib/core` — shared C library for light control and connector registration.
- `lib/connectors/kasa` — TP-Link Kasa connector (legacy port 9999 behaviour only).
- `lib/connectors/debug` — debug connector that prints commands instead of sending them.
- `server` — Go HTTP server (`/api/on`, `/api/off`, `/api/brightness`, `/api/hsv`, `/api/temp`).
- `interpreter` — OCaml interpreter for the Sun script language (`scripts/main.sun`).
- `web` — Next.js dashboard (WIP; superseded by the target React+Vite dashboard).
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
`--check`, Q12 package names and the Go module path (`server/go.mod` currently
says `github.com/william/apollo-server` while the git remote is
`github.com/williammgalvin/apollo` — reconcile deliberately, updating every
import, not by silently renaming), Q13 dashboard API URL, Q15 HTTP validation
status codes (`400`/`502` proposed).

## Metadata debt

- `interpreter/interpreter.opam` is generated from `interpreter/dune-project`
  by dune. It was hand-edited to match the fixed `dune-project` (real source
  URL, MIT license, real authors) because no OCaml/dune toolchain was
  available when Task 1 landed; regenerate it with `dune build` once the
  toolchain is present and drop this note.
- License holder: MIT `LICENSE.md` names William Galvin (2026), per repo
  hints (`lib/core/src/apollo.c`: "Developed by William Galvin"; git remote).
