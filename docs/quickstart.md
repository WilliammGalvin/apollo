---
id: quickstart
title: Quickstart
slug: /quickstart
---

# Quickstart

Build Apollo and run the example scene.
Everything below uses the debug driver, which prints commands instead of
sending them, so you need no device for any of it. Lights are the
worked example; registered devices and third-party drivers follow
exactly the same path.

## Before you start

- CMake 3.20+
- A C compiler toolchain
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

This rebuilds, then runs the C test suites (`ctest`) and the OCaml
test suite. The tests use the debug driver and near-zero waits, so
they need no bulb either.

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
LD_LIBRARY_PATH=build _build/default/apps/interpreter/bin/main.exe run <file.sun>
```

Replace `<file.sun>` with your scene file. With an installed tree,
`apollo run <file.sun>` is the same command (see
[Manage drivers and devices](#manage-drivers-and-devices) below).

Exit codes tell you how a run went:

- `0`: the scene ran.
- `1`: a parse or checker error, or a device failed at runtime. A
  checker error is reported before any device is contacted, so a
  mistyped color or an out-of-range value never reaches a bulb.
- `2`: bad command line. The CLI prints usage and stops.
- `130`: interrupted (SIGINT). Queued commands are cancelled,
  running ones finish, and the process exits.

## Manage drivers and devices

```bash title="Terminal"
apollo plugins list                    # discovered drivers
apollo plugins verify                  # check every plugin (static + probe)
apollo devices add kitchen --driver kasa --host 192.168.1.20
apollo devices list
apollo devices discover                # candidates drivers report
```

`apollo plugins verify` proves each plugin is valid — manifest and
descriptor agree, the library loads, and every capability builds —
without contacting hardware. Register each bulb once with
`apollo devices add`, then name it in scenes with
`@device kitchen`. Scenes can also declare inline one-offs:
`@device spare using "debug"`.

If a real bulb does not respond, check the driver name in your `@device`
declaration, then run the scene with the debug driver to see what would
have been sent.

> `make run` only runs the finite example. A scene with
> `loop inf:` runs until you interrupt it, so run those by hand and
> never in automated tests.

Next, [write your own Sun scene](./sun-examples.md).
