# Apollo

Apollo is a smart-light control project built around a C lighting core,
pluggable drivers, a Go HTTP API, an OCaml interpreter for the `Sun` lighting
script language, a `sun-lsp` language server, and a dashboard. The layered
restructure described in `docs/superpowers/plans/2026-12-18-apollo-overhaul.md`
(drivers → C interface → OCaml/TypeScript APIs → apps) has landed; see
`AGENTS.md` for contributor rules and `docs/sun-language.md` for the canonical
Sun spec (`@` directives, `start:` entry).

## What’s in the repo

- `lib/core`: shared C library for light control and connector registration.
- `lib/drivers/kasa`: TP-Link Kasa driver (legacy port 9999 behaviour only).
- `lib/drivers/debug`: debug driver that prints commands instead of sending them.
- `lib/ocaml`: reusable OCaml API (`Apollo` module) over `libapollo.so`.
- `apps/server`: Go HTTP server (`/api/on`, `/api/off`, `/api/brightness`,
  `/api/hsv`, `/api/temp`).
- `apps/interpreter`: OCaml interpreter for Sun; finite debug examples under
  `apps/interpreter/examples/`.
- `apps/lsp`: `sun-lsp` language server (diagnostics, hover, completion,
  definition, document symbols) over stdio JSON-RPC.
- `lib/typescript`: `@apollo/typescript` HTTP client library
  (`createApolloClient`, `ApolloError`).
- `apps/dashboard`: React+Vite dashboard consuming `@apollo/typescript`
  (replaces the deleted Next.js `web/` app).
- `editors/{vscode,nvim}`: Sun highlighting and LSP client support mirroring
  `docs/sun-language.md`.

## Architecture

Layering is strict: **drivers → C interface → OCaml/TypeScript API →
apps**. Apps must not duplicate FFI, endpoint, or driver logic.

The C layer (`lib/core`) defines an `apollo_light_t` plus a connector
interface. Drivers register themselves under a name such as `kasa` or `debug`,
and the core library uses them to build and send light commands. New hardware
is a new driver under `lib/drivers/<name>/`; core and callers stay unchanged
(see `lib/drivers/README.md` for the driver contract).

Above the C interface sit two APIs over the same library: an OCaml API
(`lib/ocaml`, module `Apollo`) for OCaml consumers, and a Go server
(`apps/server`) fronting the C API over HTTP for the TypeScript API
(`lib/typescript`), which the React+Vite dashboard (`apps/dashboard`)
consumes. Browsers use the TypeScript API — they cannot call `libapollo.so`
directly.

The Sun interpreter (`apps/interpreter`) and the language server (`apps/lsp`)
share one OCaml frontend (lexer, parser, AST with source ranges, semantic
checker `Sun_check`); editor support lives in `editors/{vscode,nvim}`.

## Prerequisites

- CMake 3.20+
- A C compiler toolchain
- Go 1.22+
- OCaml with `dune` and `menhir` (e.g. an opam switch:
  `eval $(opam env --switch=apollo)`)
- Node.js 20+ and npm

## Build

Build the native libraries, the OCaml interpreter, and `sun-lsp` from the
repository root:

```bash
make build
```

This runs CMake for the C libraries and `dune build` for the interpreter and
the language server.

Run the test suites (C build, `dune test`, the Go server tests, and the
TypeScript client tests — run `npm install` at the repo root first) with:

```bash
make test
```

## Run

Run the OCaml interpreter demo from the repository root:

```bash
make run
```

This executes the interpreter against the finite debug-driver example at
`apps/interpreter/examples/finite.sun` and expects the shared libraries to be
present in `build/`. To run your own script, use the built binary (it is not
installed on `PATH` by `make build`, and needs `build/` on `LD_LIBRARY_PATH`
to find `libapollo.so`, as `make run` sets it):

```bash
LD_LIBRARY_PATH=build _build/default/apps/interpreter/bin/main.exe <file.sun>
```

If you have put a `sun` binary on `PATH` yourself, `sun <file.sun>` is the
same command. Checker/parse errors exit 1 before any device is contacted; a
missing script argument exits 2 with usage.

Run the Go API server:

```bash
make server
```

The server listens on `:8080` and initializes a light named `lighta`.

## LSP and editors

`sun-lsp` (built by `make build`) speaks stdio JSON-RPC and provides
diagnostics (`source="sun"`, from the same `Sun_check` the interpreter uses),
hover, completion, definition, and document symbols. Editor support:

- VS Code: the extension in `editors/vscode` spawns the binary named by the
  `sun.lsp.path` setting (default `"sun-lsp"` on `PATH`); grammar in
  `editors/vscode/syntaxes/sun.tmLanguage.json`.
- Neovim: put `editors/nvim` on `runtimepath` for highlighting and load
  `editors/nvim/lsp.lua` for the built-in LSP client snippet — see
  `editors/nvim/README.md`.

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

### Documentation site

The Docusaurus documentation site (`@apollo/docs`, in `apps/docs`) is a
root npm workspace alongside the dashboard and TypeScript client. Install
once at the repo root, then run it locally or build it:

```bash
npm install
npm run start -w @apollo/docs
npm run build -w @apollo/docs
```

The site's pages — the authored guides and the canonical Sun spec —
live in one tree in `docs/` and are served by a single docs instance
under `/docs/` (the spec at `/docs/sun-language`). The spec file stays
at `docs/sun-language.md` and remains the reference for Sun's grammar
and ranges.

## API

The Go server in `apps/server` exposes these endpoints. The paths, query
contract, success shapes, and default device are preserved; validation is
enforced (`400` on missing/non-integer/out-of-range numeric params, `404`
on an unknown device, `502` when the native device command fails):

- `GET /api/on?name=<device>` → `200 {"status":"on"}`
- `GET /api/off?name=<device>` → `200 {"status":"off"}`
- `GET /api/brightness?name=<device>&v=<0-100>` → `200 {"status":"brightness <v>"}`
- `GET /api/hsv?name=<device>&h=<0-360>&s=<0-100>&v=<0-100>` → `200 {"status":"hsv <h> <s> <v>"}`
- `GET /api/temp?name=<device>&t=<1800-10000>` → `200 {"status":"temp <t>"}` (`t` must be an integer from 1800 to 10000)

Error bodies are `{"error":"…"}` (`unknown device` for `404`,
`device command failed` for `502`).

If `name` is omitted, the server defaults to `lighta`. For hardware-free
testing, `APOLLO_SERVER_DRIVER=debug make server` selects the debug driver
instead of the default Kasa driver for `lighta`.

## Release

All packages are versioned `1.0.0-beta.1` (root npm workspace,
`@apollo/typescript`, `@apollo/dashboard`, `@apollo/docs`, and the opam
package); the VS Code extension uses numeric `1.0.0`.

The first release, `v1.0.0-beta.1`, is published as a GitHub prerelease with
built artifacts attached (native libraries, `sun`, `sun-lsp`, dashboard and
docs builds). CI (`.github/workflows/ci.yml`) runs the C, Go, OCaml, and
Node suites on pushes and pull requests. The release checklist lives in
`CHANGELOG.md` under “Release checklist”.

## Notes

- The debug driver is useful for local development because it logs commands instead of talking to hardware.
- `make clean` removes the native build output and cleans the interpreter build artifacts.
