# Sun support in Neovim

Highlighting for `*.sun` files (filetype `sun`) plus an optional LSP
client snippet for the `sun-lsp` server.

## Highlighting

Put this directory on `runtimepath` so `ftdetect/sun.vim` and
`syntax/sun.vim` are picked up, e.g. in `init.lua`:

```lua
vim.opt.runtimepath:append("~/projects/apollo/editors/nvim")
vim.cmd("filetype plugin indent on")
vim.cmd("syntax on")
```

## LSP (sun-lsp)

1. Build the server: `dune build` from the Apollo repo root produces
   `_build/default/apps/lsp/bin/main.exe` (an installed tree puts it
   at `<prefix>/bin/sun-lsp`). Put it on `PATH` as `sun-lsp`
   (symlink or copy), or edit the `cmd` in `lsp.lua`.
2. Load the snippet once from your config:

   ```lua
   dofile(vim.fn.expand("~/projects/apollo/editors/nvim/lsp.lua"))
   ```

   It registers a `FileType` autocmd for `sun` buffers that starts the
   built-in client with `vim.lsp.start({ name = "sun-lsp", cmd = { "sun-lsp" } })`.

Then opening a `.sun` file gives diagnostics (`publishDiagnostics`),
hover (device `host:port via driver`, colour `rgb(...) ≈ hsv(...)`),
completion (`@` directives, declared names, statement keywords),
go-to-definition to the `@device`/`@color`/`@group` declaration, and
document symbols for the declarations.
