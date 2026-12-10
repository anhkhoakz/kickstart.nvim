-- [[ Language profiles ]]
--
-- Built-in data for the language catalog (`lua/catalog.lua`). Each entry is
-- pure metadata — the tool adapters in `lua/kickstart/plugins/` read it and
-- never declare language metadata themselves.
--
-- To add or override a language without touching this file, create
-- `lua/custom/languages.lua` and call `require("catalog").register { ... }`
-- from there; it is loaded at the end of this module, before any tooling
-- module reads the catalog.

local catalog = require("catalog")

-- Lua (the configuration language itself). `stylua` formats via conform's CLI
-- — it is deliberately NOT an LSP server (see the catalog note in the plan):
-- that avoids spawning a second client on every Lua buffer.
catalog.register({
  name = "lua",
  filetypes = { "lua" },
  parsers = { "lua", "luadoc" },
  lsp = { "lua_ls" },
  formatters = { lua = { "stylua" } },
  linters = { lua = { "luacheck" } },
  mason = { "stylua" },
  format_on_save = true,
})

-- Python: `ruff` formats, `ty` type-checks through LSP.
catalog.register({
  name = "python",
  filetypes = { "python" },
  parsers = { "python" },
  lsp = { "ty" },
  formatters = { python = { "ruff" } },
  linters = { python = { "ruff" } },
  mason = { "ruff" },
  format_on_save = true,
})

-- Rust: `rust_analyzer` via LSP; `rustfmt` formats on save. `rustfmt` comes
-- from the Rust toolchain (it is not a mason package), so it is not listed
-- under `mason`.
catalog.register({
  name = "rust",
  filetypes = { "rust" },
  parsers = { "rust" },
  lsp = { "rust_analyzer" },
  formatters = { rust = { "rustfmt" } },
  format_on_save = true,
})

-- Shell: `sh` is the filetype Neovim assigns to .sh/.bash buffers (`.zsh`
-- gets `zsh`); `shfmt` formats and `shellcheck` lints on write — no
-- format-on-save opt-in, use <leader>f. Both binaries also exist on PATH
-- via Homebrew; they are listed under `mason` so the ensure list covers them.
catalog.register({
  name = "shell",
  filetypes = { "bash", "sh", "zsh" },
  parsers = { "bash" },
  formatters = { sh = { "shfmt" } },
  linters = { sh = { "shellcheck" } },
  mason = { "shfmt", "shellcheck" },
})

-- Markdown: `rumdl` formats on save (conform's built-in definition:
-- `rumdl fmt --stdin-filename $FILENAME -`) and lints on write (async, see
-- `lint.lua`). Both use the same binary from the same `mason` package.
catalog.register({
  name = "markdown",
  filetypes = { "markdown" },
  parsers = { "markdown", "markdown_inline" },
  formatters = { markdown = { "rumdl" } },
  linters = { markdown = { "rumdl" } },
  mason = { "rumdl" },
  format_on_save = true,
})

catalog.register({
  name = "json",
  filetypes = { "json", "jsonc" },
  parsers = { "json" },
  formatters = { json = { "oxfmt" }, jsonc = { "oxfmt" } },
  format_on_save = true,
})

catalog.register({
  name = "yaml",
  filetypes = { "yaml" },
  parsers = { "yaml" },
  format_on_save = true,
})

-- TOML: `tombi` provides LSP diagnostics and formats on save.
catalog.register({
  name = "toml",
  filetypes = { "toml" },
  parsers = { "toml" },
  lsp = { "tombi" },
  formatters = { toml = { "tombi" } },
  mason = { "tombi" },
  format_on_save = true,
})

-- Web languages: `tsc` (TypeScript 7 native LSP) type-checks, `oxfmt`
-- formats JavaScript and TypeScript on save. `html`/`*react` filetypes are
-- claimed so their tools cannot be registered by a conflicting profile.
catalog.register({
  name = "web",
  filetypes = { "html", "javascript", "javascriptreact", "typescript", "typescriptreact" },
  parsers = { "html", "javascript", "typescript" },
  lsp = { "tsc" },
  formatters = {
    javascript = { "oxfmt" },
    typescript = { "oxfmt" },
  },
  format_on_save = true,
})

-- Go: `gopls` via LSP and `delve` for debugging. The DAP integration is
-- loaded only because this profile declares `delve`; remove the profile and
-- Go debugging disappears with it (language-scoped DAP).
catalog.register({
  name = "go",
  filetypes = { "go", "gomod", "gowork" },
  parsers = { "go" },
  lsp = { "gopls" },
  dap = { "delve" },
})

-- C/C++: `clangd` via LSP.
catalog.register({
  name = "c",
  filetypes = { "c", "cpp" },
  parsers = { "c" },
  lsp = { "clangd" },
  format_on_save = true,
})

-- Neovim runtime files (editing this configuration).
catalog.register({
  name = "nvim",
  filetypes = { "vim", "vimdoc" },
  parsers = { "vim", "vimdoc", "query", "diff" },
})

-- Optional user extensions: register new profiles or extend/override the
-- built-ins above without editing this file.
local extension = vim.fs.joinpath(vim.fn.stdpath("config"), "lua", "custom", "languages.lua")
if vim.uv.fs_stat(extension) then
  require("custom.languages")
end

-- vim: ts=2 sts=2 sw=2 et
