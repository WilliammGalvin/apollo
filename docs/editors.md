---
id: editors
title: Editors and LSP
slug: /editors
---

# Editors and LSP

`sun-lsp` runs the same checker the interpreter uses (`Sun_check`)
inside your editor, so Sun mistakes show up as you type, before the
program runs.

## What the server gives you

`sun-lsp` lives in `apps/lsp`, is built by `make build`, and speaks
JSON-RPC over stdio. It provides:

- **Diagnostics**: the same errors the interpreter reports, marked
  with `source="sun"`. If your editor flags a program, the interpreter
  would reject it too, and you see the error before any device is
  contacted.
- **Hover**: information about the device, color, or group under the
  cursor.
- **Completion**: suggestions that fit where you are typing.
- **Definition**: jump from a name to where you declared it.
- **Document symbols**: your `@device`, `@color`, and `@group`
  declarations in an outline view.

`Sun_check` is shared with the interpreter, so the errors you see in
your editor are the errors the interpreter would report.
[Write Sun scenes](./sun-examples.md) covers the language the
diagnostics enforce.

## VS Code

The extension in `editors/vscode` starts the binary named by the
`sun.lsp.path` setting, which defaults to `"sun-lsp"` on your `PATH`.
Syntax highlighting is in
`editors/vscode/syntaxes/sun.tmLanguage.json`.

Build `sun-lsp` with `make build`, put it on your `PATH` (or set
`sun.lsp.path`), then follow the
[VS Code extension README](https://github.com/WilliammGalvin/apollo/blob/main/editors/vscode/README.md)
for the development-host steps.

## Neovim

Add `editors/nvim` to your `runtimepath` for highlighting of `*.sun`
files, and load `editors/nvim/lsp.lua` for the built-in LSP client
snippet. Both steps are described in the
[Neovim README](https://github.com/WilliammGalvin/apollo/blob/main/editors/nvim/README.md).
