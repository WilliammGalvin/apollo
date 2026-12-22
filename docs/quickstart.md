---
id: quickstart
title: Quickstart
slug: /quickstart
description: Build Apollo and run your first Sun scene, with no device attached.
---

# Quickstart

Build Apollo and run the example scene. Everything below uses the
debug driver, which prints commands instead of sending them, so
you need no device for any of it. The examples use lights;
registered devices and third-party drivers follow the same path.

## Before you start

- CMake 3.20+
- A C compiler toolchain
- OCaml with `dune`, `menhir`, `sedlex`, `ctypes`, and
  `ctypes-foreign`. Put your opam switch on `PATH`, for example:
  `eval $(opam env --switch=apollo)`

## Build

From the repository root:

```bash title="Terminal"
make build
```

This builds the C libraries and plugins with CMake, then the Sun
interpreter and `sun-lsp` with `dune`.

## Run a scene

```bash title="Terminal"
make run
```

This runs the example scene at
`apps/interpreter/examples/finite.sun`. The debug driver prints
each command instead of sending it. Every printed line starts with
the elapsed time since the first command, such as
`[DEBUG +506ms]`, so you can see waits and settle gaps as jumps
between lines, and parallel branches starting at the same time.

To run a scene of your own, install the build and put its `bin`
directory on your `PATH`:

```bash title="Terminal"
cmake --install build --prefix "$HOME/.local"
export PATH="$HOME/.local/bin:$PATH"
apollo run <file.sun>
```

Replace `<file.sun>` with your scene file.

Exit codes tell you how a run went:

- `0`: the scene ran.
- `1`: a parse or checker error, or a device failed at run time. A
  checker error is reported before any device is contacted, so a
  mistyped color or an out-of-range value never reaches a bulb.
- `2`: bad command line. The CLI prints usage and stops.
- `130`: interrupted (Ctrl-C). Queued commands are cancelled,
  running ones finish, and the process exits.

`make run` only runs the finite example. A scene with `loop inf:`
runs until you interrupt it, so run those by hand.

Next, [write your own Sun scene](./sun-examples.md), or put real
devices to work in [Drivers & devices](./drivers-and-devices.md).
