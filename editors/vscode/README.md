# Sun language support for VS Code

Grammar highlighting plus a thin LSP client (plan Task 11) that spawns
the `sun-lsp` binary over stdio. All language logic lives in the OCaml
server (`apps/lsp`); this extension only wires VS Code to it.

## Run

1. Build `sun-lsp` (`dune build` at the Apollo repo root) and put it on
   `PATH`, or set `sun.lsp.path` below.
2. `npm install && npm run compile` in this directory.
3. Open this directory in VS Code and press `F5` (Extension Development
   Host), then open a `.sun` file. Activation is `onLanguage:sun`.

## Settings

- `sun.lsp.path` (default `"sun-lsp"`): path/command for the language
  server binary. It is read when the client starts; changing it
  restarts the client.
