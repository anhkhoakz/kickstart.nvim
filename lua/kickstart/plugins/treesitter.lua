-- [[ Configure Treesitter ]]
--  Used to highlight, edit, and navigate code
--
--  See `:help nvim-treesitter-intro`
--
--  Deferred to the first BufReadPre (before any buffer is read) so the
--  FileType autocmd below exists in time for the very first file; the
--  FileType trigger covers buffers created without a read (`:enew`,
--  `:set ft=…`), and setup attaches the current buffer for that case.
--
--  Kept off 'runtimepath' until then (`defer_register`): nvim-treesitter's
--  plugin/ files register the filetype→parser map and the custom query
--  predicates, and pull in the `vim.treesitter.*` core (~3 ms) — all needed
--  only once a buffer with a parser is read.

local plugins = require("core.plugins")

-- Parser requirements come from the language catalog (`lua/catalog.lua`) —
--  one list per language profile, merged here. Installation is EXPLICIT only:
--  run `:InstallParsers` (or `:TSInstall <name>` / `:TSUpdate`) — nothing is
--  ever downloaded during startup or while editing (plan: no network in
--  normal use).

---@param buf integer
---@param language string
local function treesitter_try_attach(buf, language)
  -- Check if the buffer is valid (might not be after install completes)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end

  -- Check if a parser exists and load it
  if not vim.treesitter.language.add(language) then
    return
  end

  -- Enable syntax highlighting and other treesitter features
  vim.treesitter.start(buf, language)

  -- Enable treesitter based folds
  -- For more info on folds see `:help folds`
  vim.wo.foldexpr = "v:lua.vim.treesitter.foldexpr()"
  vim.wo.foldmethod = "expr"
  vim.opt.foldenable = true
  vim.opt.foldlevel = 99
  vim.opt.foldlevelstart = 99
  vim.opt.fillchars = { fold = " " }

  -- Check if treesitter indentation is available for this language, and if so enable it
  -- in case there is no indent query, the indentexpr will fallback to the vim's built in one
  local has_indent_query = vim.treesitter.query.get(language, "indents") ~= nil

  -- Enable treesitter based indentation
  if has_indent_query then
    vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
  end
end

---@param args table
local function on_filetype(args)
  local buf, filetype = args.buf, args.match

  local language = vim.treesitter.language.get_lang(filetype)
  if not language then
    return
  end

  -- Attach only if a parser is available; never install here (that would
  --  hit the network and stall the FileType handler). Missing parsers are
  --  installed explicitly via `:InstallParsers` / `:TSInstall <name>`.
  --  `treesitter_try_attach` checks availability via
  --  `vim.treesitter.language.add()` and bails out quietly if absent.
  treesitter_try_attach(buf, language)
end

---FileType patterns for the FileType trigger: every filetype owned by a
---catalog profile (the profiles cover all languages with declared parsers).
---@return string[]
local function profile_filetypes()
  local catalog = require("catalog")
  local seen, patterns = {}, {}
  for _, profile in ipairs(catalog.list()) do
    for _, ft in ipairs(profile.filetypes or {}) do
      if not seen[ft] then
        seen[ft] = true
        patterns[#patterns + 1] = ft
      end
    end
  end
  return patterns
end

plugins.register("treesitter", {
  spec = { { src = "https://github.com/nvim-treesitter/nvim-treesitter", version = "main" } },
  defer_register = true,
  events = { "BufReadPre" },
  filetypes = profile_filetypes(),
  setup = function()
    local parsers = require("catalog").parsers()

    vim.api.nvim_create_user_command("InstallParsers", function()
      require("nvim-treesitter").install(parsers)
    end, { desc = "Install the base Treesitter parsers" })

    vim.api.nvim_create_autocmd("FileType", {
      group = vim.api.nvim_create_augroup("kickstart-treesitter", { clear = true }),
      callback = on_filetype,
    })

    -- Activation may have happened *during* this buffer's FileType event
    -- (FileType trigger), which the autocmd above just missed — attach now.
    local buf = vim.api.nvim_get_current_buf()
    local ft = vim.bo[buf].filetype
    if ft ~= "" then
      on_filetype({ buf = buf, match = ft })
    end
  end,
})

-- vim: ts=2 sts=2 sw=2 et
