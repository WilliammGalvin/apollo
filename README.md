# Apollo

Apollo is a smart-light control project built around a C lighting core, pluggable drivers/connectors, a Go HTTP API, an OCaml interpreter for the `Sun` lighting script language, and a dashboard.

> **Migration in progress:** Apollo is being restructured into a layered
> architecture — drivers → C interface → OCaml/TypeScript APIs → apps (see
> `docs/superpowers/plans/2026-12-18-apollo-overhaul.md` and `AGENTS.md`).
> The layout described below is the **target** layout; items marked
> “currently” still live at their old paths in this tree. Sun syntax is also
> migrating from `#`/`main:` to `@`/`start:` (canonical spec:
> `docs/sun-language.md`).

## What’s in the repo

Current tree:

- `lib/core`: shared C library for light control and connector registration.
- `lib/connectors/kasa`: TP-Link Kasa connector implementation (target: `lib/drivers/kasa`).
- `lib/connectors/debug`: local debug connector that prints commands instead of sending them (target: `lib/drivers/debug`).
- `apps/server`: Go HTTP server that exposes a simple REST API for lights.
- `apps/interpreter`: OCaml interpreter for the `Sun` script language (the reusable OCaml API lives in `lib/ocaml`).
- `lib/typescript`: `@apollo/typescript` HTTP client library (`createApolloClient`, `ApolloError`).
- `apps/dashboard`: React+Vite dashboard consuming `@apollo/typescript` (replaces the deleted Next.js `web/` app).

Target additions: `apps/lsp` (`sun-lsp` language server) and
`editors/{vscode,nvim}` highlighting, both mirroring `docs/sun-language.md`.

## Architecture

Target layering is strict: **drivers → C interface → OCaml/TypeScript API →
apps**. Apps must not duplicate FFI, endpoint, or driver logic.

The C layer (`lib/core`) defines an `apollo_light_t` plus a connector
interface. Drivers register themselves under a name such as `kasa` or `debug`,
and the core library uses them to build and send light commands. New hardware
is a new driver under `lib/drivers/<name>/`; core and callers stay unchanged.

Above the C interface sit two APIs over the same library: an OCaml API
(`lib/ocaml`, module `Apollo`) for OCaml consumers, and a Go server
(`apps/server`) fronting the C API over HTTP for the TypeScript API
(`lib/typescript`), which the React+Vite dashboard (`apps/dashboard`)
consumes. Browsers use the TypeScript API — they cannot call `libapollo.so`
directly.

The Sun interpreter (`apps/interpreter`) and the language server (`apps/lsp`)
share one OCaml frontend (lexer, parser, AST with ranges, semantic checker);
editor support lives in `editors/{vscode,nvim}`.

Today, the Go server embeds the native libraries through cgo and exposes endpoints like `/api/on`, `/api/off`, `/api/brightness`, `/api/hsv`, and `/api/temp`. The interpreter reads a `Sun` script and executes light commands against the native library; the finite debug-driver example lives at `apps/interpreter/examples/finite.sun`. The dashboard in `apps/dashboard` is a minimal React+Vite app that talks to the API through `@apollo/typescript`.

## Prerequisites

- CMake 3.20+
- A C compiler toolchain
- Go 1.22+
- OCaml with `dune` and `menhir`
- Node.js 20+ and npm

## Build

Build the native libraries and the OCaml interpreter from the repository root:

```bash
make build
```

This runs CMake for the C libraries and `dune build` inside
`apps/interpreter/`.

## Run

Run the OCaml interpreter demo from the repository root:

```bash
make run
```

This executes the interpreter against the finite debug-driver example at
`apps/interpreter/examples/finite.sun` and expects the shared libraries to be
present in `build/`.

Run the test suites (C build, `dune test`, the Go server tests, and the
TypeScript client tests — run `npm install` at the repo root first) with:

```bash
make test
```

Run the Go API server:

```bash
make server
```

The server listens on `:8080` and currently initializes a light named `lighta`.

## Frontend

The dashboard is the React+Vite app in `apps/dashboard`, consuming the
TypeScript API in `lib/typescript` (`@apollo/typescript`, a root npm
workspace alongside `@apollo/dashboard`). Install once at the repo root,
then start the dashboard:

```bash
npm install
npm run dev -w @apollo/dashboard
```

By default, the page expects the API server at `http://localhost:8080/api`;
set `VITE_APOLLO_API_URL` to override it.

## API

The Go server in `apps/server` exposes these endpoints. The paths, query
contract, success shapes, and default device are preserved; validation is
enforced (`400` on missing/non-integer/out-of-range numeric params, `404`
on an unknown device, `502` when the native device command fails):

- `GET /api/on?name=<device>` → `200 {"status":"on"}`
- `GET /api/off?name=<device>` → `200 {"status":"off"}`
- `GET /api/brightness?name=<device>&v=<0-100>` → `200 {"status":"brightness <v>"}`
- `GET /api/hsv?name=<device>&h=<0-360>&s=<0-100>&v=<0-100>` → `200 {"status":"hsv <h> <s> <v>"}`
- `GET /api/temp?name=<device>&t=<kelvin-ish value>` → `200 {"status":"temp <t>"}` (`t` must be an integer; its numeric range is still open decision Q1)

Error bodies are `{"error":"…"}` (`unknown device` for `404`,
`device command failed` for `502`).

If `name` is omitted, the server defaults to `lighta`. For hardware-free
testing, `APOLLO_SERVER_DRIVER=debug make server` selects the debug driver
instead of the default Kasa driver for `lighta`.

## Notes

- The debug connector is useful for local development because it logs commands instead of talking to hardware.
- `make clean` removes the native build output and cleans the interpreter build artifacts.