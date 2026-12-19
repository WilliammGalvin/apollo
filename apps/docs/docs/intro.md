---
id: intro
title: Welcome to Apollo
slug: /intro
---

# Welcome to Apollo

Apollo is a small, layered way to control smart lights without being locked inside one vendor's app: you describe what you want in plain terms, a driver contract carries that request to the hardware (or, happily, to a debug printout instead), and several friendly front doors — a script language, an HTTP API, a dashboard, and your editor — all talk to the same core. This page gives you the story and the tour; the pages after it give you the commands.

Apollo is a smart-light control project built around a C lighting core, pluggable drivers, a Go HTTP API, an OCaml interpreter for the `Sun` lighting script language, a `sun-lsp` language server, and a dashboard. The layered restructure (drivers → C interface → OCaml/TypeScript APIs → apps) has landed. That summary is the project's own description in the [README](https://github.com/WilliammGalvin/apollo/blob/main/README.md) — when this site and the README ever disagree, the README and the canonical files it points to win.

## Two ways through

There is one story here, walked two ways. Pick whichever sounds like you:

- **If you're here to learn what Apollo is:** welcome → [Sun in practice](./sun-examples.md) → [Architecture](./architecture.md) → [Decisions](./decisions.md). You'll get the idea, see a complete scene script, understand why the layers exist, and read the honest open-problems page last.
- **If you're here to build and run something:** [Quickstart](./quickstart.md) → [Sun in practice](./sun-examples.md) → [APIs](./apis.md) → [Editors](./editors.md) → the [Sun spec](/spec/sun-language). You'll get working commands first, then reference depth on demand.

## The tour

Every component in the repo, in the order the story introduces it. Each gets one honest sentence and a link onward — nothing here is presented as finished beyond what the sources claim.

1. **C core and registry** (`lib/core`) — the shared C library for light control and connector registration: the `apollo_light_t` contract between drivers and every caller. Start with [Architecture](./architecture.md).
2. **Kasa driver** (`lib/drivers/kasa`) — the TP-Link Kasa driver, with legacy port 9999 behaviour only. That limitation is stated plainly in the [README](https://github.com/WilliammGalvin/apollo/blob/main/README.md) and repeated wherever it matters here. The driver contract is summarized on [Architecture](./architecture.md).
3. **Debug driver** (`lib/drivers/debug`) — a driver that prints commands instead of sending them to hardware. It's the reason nothing in this documentation needs a physical bulb: the [Quickstart](./quickstart.md) runs on it first.
4. **OCaml API** (`lib/ocaml`) — a reusable OCaml API (module `Apollo`) over `libapollo.so`, so OCaml apps never touch ctypes themselves. See [Architecture](./architecture.md).
5. **Go HTTP server** (`apps/server`) — the HTTP front-end over the same C API on `:8080`, with default device `lighta`. Endpoints, ranges, and error codes are on [APIs](./apis.md).
6. **TypeScript client** (`lib/typescript`) — `@apollo/typescript`, the browser-safe HTTP client (`createApolloClient`) over the Go server, since browsers cannot call `libapollo.so` directly. Usage is on [APIs](./apis.md).
7. **Dashboard** (`apps/dashboard`) — the React + Vite dashboard consuming `@apollo/typescript`. Starting it is in the [Quickstart](./quickstart.md); its API-URL setting is on [APIs](./apis.md).
8. **Sun interpreter and shared checker** (`apps/interpreter`) — the OCaml Sun scene runner, sharing one frontend (lexer, parser, ranged AST, semantic checker `Sun_check`) with the language server. [Sun in practice](./sun-examples.md) teaches the language by example; the [Sun spec](/spec/sun-language) governs it.
9. **`sun-lsp`** (`apps/lsp`) — the Sun language server over stdio JSON-RPC: diagnostics from the same `Sun_check` the interpreter uses, plus hover, completion, definition, and document symbols. See [Editors](./editors.md).
10. **VS Code and Neovim support** (`editors/{vscode,nvim}`) — highlighting and LSP client support mirroring the Sun spec. Setup summaries and repository links are on [Editors](./editors.md).

## Please note: current limitations

Two honest caveats, sourced rather than invented:

- Kasa support is legacy port 9999 behaviour only ([README](https://github.com/WilliammGalvin/apollo/blob/main/README.md)).
- The current release is `1.0.0-beta.1` (all packages versioned to match) and the release checklist lives in [`CHANGELOG.md`](https://github.com/WilliammGalvin/apollo/blob/main/CHANGELOG.md).

We'd rather tell you that here than have you discover it with a screwdriver in hand.

## Go deeper

- Project overview, build commands, and API truth: [README.md](https://github.com/WilliammGalvin/apollo/blob/main/README.md)
- Contributor rules and the ask-before-changing list: [AGENTS.md](https://github.com/WilliammGalvin/apollo/blob/main/AGENTS.md)
- The Sun language, normatively: the [Sun spec](/spec/sun-language) (served from `docs/sun-language.md` in the repository)
