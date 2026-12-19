---
id: quickstart
title: Quickstart
slug: /quickstart
---

# Quickstart

Build Apollo, run the example scene, and start the server and dashboard.
Everything below uses the debug driver, which prints commands instead of
sending them, so you need no bulb for any of it.

## Before you start

- CMake 3.20+
- A C compiler toolchain
- Go 1.22+
- OCaml with `dune` and `menhir`. Put your opam switch on `PATH`, for
  example: `eval $(opam env --switch=apollo)`
- Node.js 20+ and npm

## Install dependencies

Run this once, from the repository root:

```bash title="Terminal"
npm install
```

## Build

```bash title="Terminal"
make build
```

`make build` builds the C libraries with CMake, then the Sun interpreter
and `sun-lsp` with `dune`.

## Run the tests

```bash title="Terminal"
make test
```

This rebuilds, then runs the OCaml, Go, and TypeScript test suites. The
tests use the debug driver and near-zero waits, so they need no bulb
either.

## Run a scene

```bash title="Terminal"
make run
```

This runs the example scene at `apps/interpreter/examples/finite.sun`.
The debug driver prints each command instead of sending it.

To run a scene of your own, call the built binary directly. `make build`
does not put it on your `PATH`, and it needs `build/` on
`LD_LIBRARY_PATH` to find `libapollo.so`:

```bash title="Terminal"
LD_LIBRARY_PATH=build _build/default/apps/interpreter/bin/main.exe <file.sun>
```

Replace `<file.sun>` with your scene file. If you have put your own `sun`
binary on `PATH`, `sun <file.sun>` runs your scene the same way.

Exit codes tell you how a run went:

- `0`: the scene ran.
- `1`: a parse or checker error. The program is rejected before any
  device is contacted, so a mistyped color or an out-of-range value
  never reaches a bulb.
- `2`: no script argument was given. The CLI prints usage and stops.

If a real bulb does not respond, check the driver name in your `@device`
declaration, then run the scene with the debug driver to see what would
have been sent.

> `make run` only runs the finite example. A scene with
> `loop inf:` runs until you interrupt it, so run those by hand and
> never in automated tests.

## Start the HTTP server

```bash title="Terminal"
APOLLO_SERVER_DRIVER=debug make server
```

The server listens on `:8080` and starts with a light named `lighta`.
The variable above selects the debug driver, so this also needs no
bulb. Running plain `make server` selects the Kasa driver for `lighta`
instead, for use with a real bulb. Endpoint details are on the
[APIs](./apis.md) page.

## Start the dashboard

With the server running, open a second terminal:

```bash title="Terminal"
npm run dev -w @apollo/dashboard
```

The dashboard expects the API at `http://localhost:8080/api`. To point
it elsewhere, set `VITE_APOLLO_API_URL`:

```bash title="Terminal"
VITE_APOLLO_API_URL=http://localhost:8080/api npm run dev -w @apollo/dashboard
```

Next, [write your own Sun scene](./sun-examples.md).
