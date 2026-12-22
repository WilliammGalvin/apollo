---
id: editors
title: Editors & LSP
slug: /editors
description: Set up Sun highlighting and the sun-lsp language server in VS Code or Neovim.
---

# Editors & LSP

`sun-lsp`, built by `make build`, is a language server for Sun. It
runs the same checker as the interpreter while you type, so an
error in your editor is an error `apollo run` would report — seen
before any device is contacted.

## What the server gives you

- **Diagnostics**: the same errors the interpreter reports.
- **Hover**: information about the device, color, or group under
  the cursor.
- **Completion**: suggestions that fit where you are typing.
- **Definition**: jump from a name to where you declared it.
- **Document symbols**: your `@device`, `@color`, and `@group`
  declarations in an outline view.

`sun-lsp` speaks JSON-RPC over stdio and lives in `apps/lsp`. The
diagnostics enforce the language covered in
[Write Sun scenes](./sun-examples.md).

## VS Code

The extension in `editors/vscode` starts the binary named by the
`sun.lsp.path` setting, which defaults to `"sun-lsp"` on your
`PATH`. Syntax highlighting is in
`editors/vscode/syntaxes/sun.tmLanguage.json`.

Build `sun-lsp` with `make build`, put it on your `PATH` (or set
`sun.lsp.path`), then follow the
[VS Code extension README](https://github.com/WilliammGalvin/apollo/blob/main/editors/vscode/README.md)
for the development-host steps.

## Neovim

Add `editors/nvim` to your `runtimepath` for highlighting of
`*.sun` files, and load `editors/nvim/lsp.lua` for the built-in LSP
client snippet. Both steps are described in the
[Neovim README](https://github.com/WilliammGalvin/apollo/blob/main/editors/nvim/README.md).
