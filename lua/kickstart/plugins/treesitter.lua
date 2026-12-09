-- [[ Configure Treesitter ]]
--  Used to highlight, edit, and navigate code
--
--  See `:help nvim-treesitter-intro`

-- NOTE: You can also specify a branch or a specific commit
vim.pack.add({ { src = "https://github.com/nvim-treesitter/nvim-treesitter", version = "main" } })

-- Parser requirements come from the language catalog (`lua/catalog.lua`) —
--  one list per language profile, merged here. Installation is EXPLICIT only:
--  run `:InstallParsers` (or `:TSInstall <name>` / `:TSUpdate`) — nothing is
--  ever downloaded during startup or while editing (plan: no network in
--  normal use).
---@type string[]
local parsers = require("catalog").parsers()

vim.api.nvim_create_user_command("InstallParsers", function()
  require("nvim-treesitter").install(parsers)
end, { desc = "Install the base Treesitter parsers" })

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

vim.api.nvim_create_autocmd("FileType", {
  callback = function(args)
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
  end,
})

-- vim: ts=2 sts=2 sw=2 et
