---
id: architecture
title: Architecture
slug: /architecture
---

# Architecture

One idea runs the whole project: a driver contract at the bottom, a C interface above it, two APIs above that, and apps on top — so a new kind of bulb means a new driver, and nothing above it has to change. This page walks those layers and follows one command on its journey from a dashboard click (or a Sun line) down to a bulb, or to a debug driver's printed line. It's the story's backbone; [`AGENTS.md`](https://github.com/WilliammGalvin/apollo/blob/main/AGENTS.md) owns the rules.

## The layers

Layering is strict: **drivers → C interface → OCaml/TypeScript APIs → apps**. Apps must not duplicate FFI, endpoint, or driver logic.

| Layer | Location | Responsibility |
|---|---|---|
| C core | `lib/core` | `apollo_light_t`, connector vtable, status enum, registry. The contract between hardware drivers and all callers; signatures preserved. |
| Drivers | `lib/drivers/{kasa,debug}` | Self-registering connector implementations (`kasa_connector_new`, `debug_connector_new`). New hardware = new driver here; core and callers unchanged. |
| OCaml API | `lib/ocaml` (module `Apollo`) | Wraps `libapollo.so` via ctypes/dlopen; status→error translation. Apps never touch ctypes. |
| Go server | `apps/server` | HTTP front-end over the same C API; `:8080`, default device `lighta`. |
| TypeScript API | `lib/typescript` (package `@apollo/typescript`) | Browser-safe HTTP client (`createApolloClient`) over the Go server — browsers cannot call `libapollo.so` directly. |
| Apps | `apps/interpreter` (Sun scene runner), `apps/dashboard` (React+Vite), `apps/lsp` (`sun-lsp`) | Consume the APIs above; share one OCaml Sun frontend (lexer, parser, AST with ranges, semantic checker — `Sun_check`). |
| Editors | `editors/{vscode,nvim}` | Highlighting/LSP client support mirroring the Sun spec. |

That table is a summary of the [layered architecture in `AGENTS.md`](https://github.com/WilliammGalvin/apollo/blob/main/AGENTS.md), which stays normative.

## One command's journey

Say someone clicks a brightness control in the dashboard, or a Sun line says `A brightness 50`:

1. **The app speaks an API.** The dashboard goes through `@apollo/typescript` to the Go server; the Sun interpreter goes through the OCaml API (`Apollo`) directly. Neither app formats hardware bytes — that's not their layer.
2. **The C core routes it.** `lib/core` defines `apollo_light_t` plus the connector interface. Drivers register themselves under a name (`kasa`, `debug`), and the core library uses the registered connector to build and send the command.
3. **The driver translates it.** A driver implements the connector vtable: serialize the command (`build_*`) and send it (`send_command`). For the debug driver, "send" means print. For Kasa, it means the wire — legacy port 9999 behaviour only, as the [README](https://github.com/WilliammGalvin/apollo/blob/main/README.md) states.
4. **Failures travel back up.** If a `build_*` or `send_command` fails, the core returns an error status to the caller instead of sending a placeholder command. From there the APIs translate it: the Go server answers `502`, the TypeScript client throws an `ApolloError`, and the Sun interpreter reports the failure rather than pretending success.

New hardware, then, is a new driver directory under `lib/drivers/<name>/`: core and callers stay unchanged. The full, normative driver contract — the five vtable functions, self-registration under a stable name, and failure propagation — lives in [`lib/drivers/README.md`](https://github.com/WilliammGalvin/apollo/blob/main/lib/drivers/README.md); this page summarizes it and links, deliberately not restating it as a competing authority.

## No hardware? That's a feature, not a footnote

Apollo is built so its tests never need a physical bulb. The debug driver prints commands instead of talking to hardware, test programs use near-zero waits (`wait 0s`, `500ms`), and a Sun program with an unknown colour/device or an out-of-range literal fails in the shared checker before any device is contacted. `loop inf:` examples are manual-only and never run in automated tests. Those testing rules are stated in full in [`AGENTS.md`](https://github.com/WilliammGalvin/apollo/blob/main/AGENTS.md) — they're the reason the [Quickstart](./quickstart.md) can promise a bulb-free first run.

## Go deeper

- Layer rules, directory map, and testing rules: [`AGENTS.md`](https://github.com/WilliammGalvin/apollo/blob/main/AGENTS.md)
- Driver contract: [`lib/drivers/README.md`](https://github.com/WilliammGalvin/apollo/blob/main/lib/drivers/README.md)
- Project overview and build truth: [README.md](https://github.com/WilliammGalvin/apollo/blob/main/README.md)
- The Sun frontend both apps share: [Sun in practice](./sun-examples.md) and the [Sun spec](/spec/sun-language)
