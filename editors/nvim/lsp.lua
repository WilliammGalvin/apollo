-- sun-lsp client snippet for Neovim's built-in LSP client (plan Task 11).
--
-- Load this file from your config once the highlighting runtime is on
-- 'runtimepath' (see editors/nvim/README.md), e.g.:
--   dofile(vim.fn.expand("~/projects/apollo/editors/nvim/lsp.lua"))
-- or copy it into ~/.config/nvim/lua/sun-lsp.lua and require it.
--
-- Requires the `sun-lsp` binary on PATH (build it with `dune build` in
-- the Apollo repo and copy/symlink apps/lsp/_build/default/bin/main.exe
-- somewhere on PATH as `sun-lsp`). To use a different path, edit the
-- cmd below: cmd = { "/absolute/path/to/sun-lsp" }.

vim.api.nvim_create_autocmd("FileType", {
  pattern = "sun",
  callback = function(args)
    vim.lsp.start({
      name = "sun-lsp",
      cmd = { "sun-lsp" },
      root_dir = vim.fs.root(args.buf, { ".sun-root", ".git" }) or vim.fn.getcwd(),
    }, { bufnr = args.buf })
  end,
})
