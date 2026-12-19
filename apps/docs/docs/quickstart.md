---
id: quickstart
title: Quickstart
slug: /quickstart
---

# Quickstart

Install, build, and run Apollo's own finite example — all without a physical bulb. The debug driver prints the commands it would have sent.

Everything below is the hardware-free path first, on purpose. The commands are the project's own, from the [README](https://github.com/WilliammGalvin/apollo/blob/main/README.md), the `Makefile`, and [AGENTS.md](https://github.com/WilliammGalvin/apollo/blob/main/AGENTS.md); this page runs them in an order a newcomer can follow, and those files remain the command reference.

## Prerequisites

- CMake 3.20+
- A C compiler toolchain
- Go 1.22+
- OCaml with `dune` and `menhir` (put your opam switch on `PATH`, e.g. `eval $(opam env --switch=apollo)`)
- Node.js 20+ and npm

## 1. Install once, at the repo root

```bash
npm install
```

From the repository root. That installs the npm workspaces (`@apollo/typescript`, `@apollo/dashboard`, `@apollo/docs`) in one go.

## 2. Build

```bash
make build
```

This runs CMake for the C libraries and `dune build` for the interpreter and `sun-lsp`.

## 3. Test

```bash
make test
```

This builds, then runs `dune test`, the Go server tests, and the TypeScript client tests. No test needs a physical bulb: the suites use the debug driver and near-zero waits.

## 4. Run the finite debug example

```bash
make run
```

This executes the interpreter against the finite debug-driver example at `apps/interpreter/examples/finite.sun` and expects the shared libraries to be present in `build/`. You'll see log lines and the light commands printed by the debug driver — your first scene, safely indoors.

To run a scene of your own, use the built binary. It is not installed on your `PATH` by `make build`, and it needs `build/` on `LD_LIBRARY_PATH` to find `libapollo.so` (the same setting `make run` uses):

```bash
LD_LIBRARY_PATH=build _build/default/apps/interpreter/bin/main.exe <file.sun>
```

Replace `<file.sun>` with the path to your scene, for example `apps/interpreter/examples/groups.sun`. If you have put a `sun` binary on your `PATH` yourself, `sun <file.sun>` is the same command without the prefix. Exit codes are worth knowing before you script anything:

- **Exit 2** — a missing script argument; the CLI prints usage and stops.
- **Exit 1** — a checker or parse error. The shared checker rejects the program before any device is contacted, so a bad colour or an out-of-range literal never reaches a bulb.
- **Exit 0** — the program ran.

That bulb isn't answering? Check the driver name in your `@device` declaration and try the debug driver first — it will show you exactly what would have been sent, no hardware required.

**Infinite loops are manual-only:** `make run` runs the finite example only. A `loop inf:` program runs until you interrupt it. Never run `loop inf:` examples in automated tests — the [Sun in practice](./sun-examples.md) page explains how finite loops teach the same idea.

## 5. Run the HTTP server (still hardware-free)

```bash
APOLLO_SERVER_DRIVER=debug make server
```

The server listens on `:8080` and initializes a light named `lighta`. The `APOLLO_SERVER_DRIVER=debug` override selects the debug driver instead of the default Kasa driver for `lighta`, so this step also needs no bulb. Plain `make server` selects the default driver — reach for it when you mean to talk to real hardware. The endpoint contract is on the [APIs](./apis.md) page.

## 6. Run the dashboard

With the server running, in a second terminal:

```bash
npm run dev -w @apollo/dashboard
```

By default the page expects the API server at `http://localhost:8080/api`; set `VITE_APOLLO_API_URL` to override it, for example:

```bash
VITE_APOLLO_API_URL=http://localhost:8080/api npm run dev -w @apollo/dashboard
```

## Go deeper

- Full command reference and API table: [README.md](https://github.com/WilliammGalvin/apollo/blob/main/README.md)
- Build/run command list and testing rules: [AGENTS.md](https://github.com/WilliammGalvin/apollo/blob/main/AGENTS.md)
- Writing your own scene: [Sun in practice](./sun-examples.md), governed by the [Sun spec](/spec/sun-language)
