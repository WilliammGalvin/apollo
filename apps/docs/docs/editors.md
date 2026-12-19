---
id: editors
title: Editors and LSP
slug: /editors
---

# Editors and LSP

The nicest moment in scripting lights is catching a mistake before the bulb does anything odd — and `sun-lsp` gives you exactly that, because your editor runs the *same* checker the interpreter runs. This page tours what the language server offers and where each editor's setup lives in the repository.

## What `sun-lsp` does

`sun-lsp` (in `apps/lsp`, built by `make build`) speaks stdio JSON-RPC and provides, from the [README's LSP section](https://github.com/WilliammGalvin/apollo/blob/main/README.md):

- **Diagnostics** — `source="sun"`, from the same `Sun_check` the interpreter uses. A program your editor flags is a program the interpreter would reject, and vice versa.
- **Hover** — device, colour, and group names explain themselves under the cursor.
- **Completion** — context-aware suggestions while you type.
- **Definition** — jump from a use to its declaration.
- **Document symbols** — your `@device` / `@color` / `@group` declarations, outlined.

The checker runs before any device is contacted, so those diagnostics are the interpreter's exit-1 errors, seen early and in place. The shared-frontend story is on the [Architecture](./architecture.md) page; the semantics behind the diagnostics are normative in the [Sun spec's execution section](/spec/sun-language).

## VS Code

The extension in `editors/vscode` spawns the binary named by the `sun.lsp.path` setting (default `"sun-lsp"` on `PATH`); grammar highlighting lives in `editors/vscode/syntaxes/sun.tmLanguage.json`. Build `sun-lsp` with `make build`, put it on `PATH` (or set `sun.lsp.path`), then follow the extension's own README for the development-host steps.

## Neovim

Put `editors/nvim` on `runtimepath` for highlighting of `*.sun` files, and load `editors/nvim/lsp.lua` for the built-in LSP client snippet. The Neovim README walks both steps.

## Go deeper

- Server behaviour in detail: [`apps/lsp/README.md`](https://github.com/WilliammGalvin/apollo/blob/main/apps/lsp/README.md)
- VS Code setup: [`editors/vscode/README.md`](https://github.com/WilliammGalvin/apollo/blob/main/editors/vscode/README.md)
- Neovim setup: [`editors/nvim/README.md`](https://github.com/WilliammGalvin/apollo/blob/main/editors/nvim/README.md)
- Language semantics the diagnostics enforce: the [Sun spec](/spec/sun-language)
