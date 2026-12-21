---
id: architecture
title: Architecture
slug: /architecture
---

# Architecture

Apollo is layered so that supporting a new kind of device means
writing one new driver plugin, and nothing else changes:

**drivers → C interface → OCaml API → apps**

Apps talk to the APIs. The APIs talk to the C core. Drivers sit at the
bottom and do the hardware-specific work.

| Layer | Location | What it does |
|---|---|---|
| Drivers | `lib/drivers/{kasa,debug,simulated_plug}` (installed as plugin packages under `share/apollo/plugins/`) | Each exports an `apollo_driver_entry` descriptor (name, endpoint kind, capabilities) and sends commands to hardware. The debug driver prints commands instead of sending them; `simulated_plug` is a power-only proof driver with no hardware. External plugins are cloned into a plugins directory and loaded with `dlopen` — no Apollo recompile. |
| C core | `lib/core` | Defines the plugin ABI (`apollo/driver.h`): capability descriptors validated at invoke time, a per-instance registry/loader, and device handles. Finds the loaded driver and routes each capability invocation to it. |
| OCaml API | `lib/ocaml` | Lets OCaml programs call the C library without touching ctypes themselves. |
| Apps | `apps/interpreter`, `apps/lsp` | The Sun interpreter and the language server, sharing one Sun frontend: lexer, parser, and the `Sun_check` checker. |
| Editors | `editors/{vscode,nvim}` | Highlighting and language-server clients for VS Code and Neovim. |

## Follow one command

Say a Sun line reads `A brightness 50`:

1. **The app calls an API.** The Sun interpreter goes through the OCaml
   API. It does not format hardware commands. That is the driver's
   job.
2. **The C core routes the command.** The command becomes a job in
   the scheduler (`apollo/scheduler.h`): jobs for one device run
   FIFO behind a settle gate, ready devices are served round-robin,
   and the core validates the invocation against the driver's
   declared capability ranges before the driver sees it.
3. **The driver sends it.** Kasa serializes the command and sends it to
   the bulb. Debug prints it instead. If building or sending fails, the
   core returns an error rather than sending anything.
4. **The error travels back.** The interpreter reports the failure
   and stops. Nothing pretends to have succeeded.

To support new hardware, publish a plugin folder (a `driver.sun`
manifest plus a shared library exporting `apollo_driver_entry`), then
`apollo plugins verify` it and register devices with
`apollo devices add` — no recompiling Apollo. The core and every app
stay as they are. The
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
