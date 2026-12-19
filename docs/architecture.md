---
id: architecture
title: Architecture
slug: /architecture
---

# Architecture

Apollo is layered so that supporting a new kind of bulb means writing
one new driver, and nothing else changes:

**drivers → C interface → OCaml and TypeScript APIs → apps**

Apps talk to the APIs. The APIs talk to the C core. Drivers sit at the
bottom and do the hardware-specific work.

| Layer | Location | What it does |
|---|---|---|
| Drivers | `lib/drivers/{kasa,debug}` | Register themselves by name (`kasa`, `debug`) and send commands to hardware. The debug driver prints commands instead of sending them. |
| C core | `lib/core` | Defines `apollo_light_t` and the connector interface every driver implements. Finds the registered driver and routes each command to it. |
| OCaml API | `lib/ocaml` | Lets OCaml programs call the C library without touching ctypes themselves. |
| Go server | `apps/server` | Puts the same C API behind HTTP on `:8080`, with a default light named `lighta`. |
| TypeScript API | `lib/typescript` | Lets web apps call the Go server. Browsers cannot load `libapollo.so`, so they go through HTTP instead. |
| Apps | `apps/interpreter`, `apps/lsp`, `apps/dashboard` | The Sun interpreter, the language server, and the dashboard. The interpreter and the language server share one Sun frontend: lexer, parser, and the `Sun_check` checker. |
| Editors | `editors/{vscode,nvim}` | Highlighting and language-server clients for VS Code and Neovim. |

## Follow one command

Say you click a brightness control in the dashboard, or a Sun line
reads `A brightness 50`. Either way:

1. **The app calls an API.** The dashboard goes through the TypeScript
   client to the Go server. The Sun interpreter goes through the OCaml
   API. Neither app formats hardware commands. That is the driver's
   job.
2. **The C core routes the command.** It looks up the driver registered
   under the device's driver name and hands the command over.
3. **The driver sends it.** Kasa serializes the command and sends it to
   the bulb. Debug prints it instead. If building or sending fails, the
   core returns an error rather than sending anything.
4. **The error travels back.** The Go server answers `502`. The
   TypeScript client throws an `ApolloError`. The interpreter reports
   the failure and stops. Nothing pretends to have succeeded.

To support new hardware, add a directory under `lib/drivers/<name>/`
that implements the connector interface and registers a name. The core
and every app stay as they are. The
[driver contract](https://github.com/WilliammGalvin/apollo/blob/main/lib/drivers/README.md)
lists the functions a driver must provide. To build your own API on
the same interface instead, see
[Drivers and the C interface](./drivers-and-c-interface.md).

## Try it with no hardware

You never need a bulb to test Apollo. The debug driver prints commands
instead of sending them, the test scenes use waits of `0s` and `500ms`,
and the Sun checker rejects an unknown device or color, or a value
outside its range, before anything reaches a device. That is why the
[Quickstart](./quickstart.md) works with no bulb attached.
