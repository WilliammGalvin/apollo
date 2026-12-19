# sun-lsp

Stdio JSON-RPC language server for Sun (binary `sun-lsp`), diagnostics MVP
(plan Task 10).

Decision gate (plan default): hand-rolled `Content-Length` framing and a
minimal JSON codec over the OCaml standard library (`lib/protocol.ml`) —
no `yojson` and no `ocaml-lsp`/`jsonrpc` dependency, and no FFI/eval lib.
The server links only the shared Sun frontend libraries
(`sun_parser`, `sun_lexer`, `sun_check`) from `apps/interpreter`, so a
diagnostic here is exactly what the interpreter would reject.

Methods: `initialize` (advertises full text sync, `textDocumentSync: 1`),
`shutdown`/`exit`, `textDocument/didOpen`, `textDocument/didChange`
(full-text replace, republishes), `textDocument/didClose` (removes the
document and clears its diagnostics). Unknown requests get `-32601`.

Diagnostics come from `Sun_check.check_program` with
`severity: 1`, `source: "sun"`, and 0-based LSP ranges. Parse errors
become one diagnostic at the fallback range line 1 col 0 — the menhir
`Error` exception carries no token range in the current frontend
(tracked debt from the plan).

```bash
dune build    # from repo root, or: cd apps/lsp && dune build
dune test     # protocol transcript tests (apps/lsp/test/test_lsp.ml)
```

Editors spawn the binary over stdio; client configuration is Task 11.
