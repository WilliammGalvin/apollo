# sun-lsp

Stdio JSON-RPC language server for Sun (binary `sun-lsp`): diagnostics MVP
(plan Task 10) plus hover/completion/definition/documentSymbol (plan Task 11).

Decision gate (plan default): hand-rolled `Content-Length` framing and a
minimal JSON codec over the OCaml standard library (`lib/protocol.ml`) —
no `yojson` and no `ocaml-lsp`/`jsonrpc` dependency, and no FFI/eval lib.
The server links only the shared Sun frontend libraries
(`sun_parser`, `sun_lexer`, `sun_check`) from `apps/interpreter`, so a
diagnostic here is exactly what the interpreter would reject.

Methods: `initialize` (advertises full text sync, `textDocumentSync: 1`,
plus hover/completion/definition/documentSymbol providers),
`shutdown`/`exit`, `textDocument/didOpen`, `textDocument/didChange`
(full-text replace, republishes), `textDocument/didClose` (removes the
document and clears its diagnostics). Unknown requests get `-32601`.

Hover/definition resolve the name token under the cursor against the
ranged AST: a device shows `name — host:port via driver`, a colour shows
`name — rgb(r,g,b) ≈ hsv(h,s,v)` (via `Sun_color.rgb_to_hsv`), a group
lists its members; definition returns the declaration's name range.
Completion is context-aware from the text before the cursor (`@`
directives at top level, declared devices/groups at statement start,
declared colours after `hsv`, devices inside `@group [...]`, statement
keywords after a target) and still works when the document has a parse
error. Document symbols are the `@device`/`@color`/`@group`
declarations in source order.

Editor clients: a thin VS Code extension in `editors/vscode` (spawns the
binary named by the `sun.lsp.path` setting, default `"sun-lsp"`, over
stdio; activation `onLanguage:sun`) and a Neovim snippet in
`editors/nvim/lsp.lua` (built-in `vim.lsp.start` on the `sun` filetype).

Diagnostics come from `Sun_check.check_program` with
`severity: 1`, `source: "sun"`, and 0-based LSP ranges. Parse errors
become one diagnostic at the fallback range line 1 col 0 — the menhir
`Error` exception carries no token range in the current frontend
(tracked debt from the plan).

```bash
dune build    # from repo root, or: cd apps/lsp && dune build
dune test     # protocol transcript tests (apps/lsp/test/test_lsp.ml)
```

Editors spawn the binary over stdio; see the client notes above.
