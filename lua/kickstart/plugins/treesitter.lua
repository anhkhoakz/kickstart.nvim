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
--
--  Large buffers (see `core.largefile`) skip highlighting, folds and
--  indentation entirely; the plugin stays installed and every normal-sized
--  buffer keeps the full behavior.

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

  -- Buffer-local record that this buffer wants treesitter folds: the fold
  -- settings themselves are window-local and are kept in sync with the
  -- displayed buffer by the BufEnter handler below.
  vim.b[buf].ts_folds = true

  -- Enable treesitter based folds
  -- For more info on folds see `:help folds`
  if vim.api.nvim_get_current_buf() == buf then
    vim.wo.foldexpr = "v:lua.vim.treesitter.foldexpr()"
    vim.wo.foldmethod = "expr"
  end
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

---Large buffers keep filetype detection but skip treesitter (highlighting,
---folds, indent): parsing a multi-megabyte buffer is the single most
---expensive thing this config can do to a first screen. See `core.largefile`.
---@param buf integer
local function drop_treesitter_state(buf)
  vim.b[buf].ts_folds = nil
  -- `vim.treesitter.stop()` is a no-op when the buffer has no highlighter
  vim.treesitter.stop(buf)
  -- Window-local fold settings survive a buffer switch: leave a previous
  -- buffer's treesitter `foldexpr` in place and every fold computation on
  -- this window would parse the large buffer.
  if
    vim.api.nvim_get_current_buf() == buf
    and vim.wo.foldmethod == "expr"
    and vim.wo.foldexpr:find("vim.treesitter", 1, true)
  then
    vim.wo.foldmethod = "manual"
  end
  if vim.bo[buf].indentexpr:find("nvim-treesitter", 1, true) then
    vim.bo[buf].indentexpr = ""
  end
end

---Window folds belong to the window, not the buffer: keep them in sync
---with the buffer being displayed. Entering a treesitter buffer restores
---its folds when a large buffer dropped them; entering a large buffer
---drops them so the foldexpr cannot parse it. Both branches are no-ops
---when the window already agrees, so buffer switches stay cheap.
---@param buf integer
local function sync_window_folds(buf)
  local is_expr = vim.wo.foldmethod == "expr" and vim.wo.foldexpr:find("vim.treesitter", 1, true) ~= nil
  if vim.b[buf].ts_folds then
    if not is_expr then
      vim.wo.foldexpr = "v:lua.vim.treesitter.foldexpr()"
      vim.wo.foldmethod = "expr"
    end
  elseif is_expr and require("core.largefile").is_large(buf) then
    vim.wo.foldmethod = "manual"
  end
end

---@param args table
local function on_filetype(args)
  local buf, filetype = args.buf, args.match

  if require("core.largefile").is_large(buf) then
    drop_treesitter_state(buf)
    return
  end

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

    -- Window folds follow the displayed buffer (see `sync_window_folds`):
    -- this is what restores folds when switching away from a large buffer
    -- and drops them when switching to one. FileType does not re-fire on a
    -- plain buffer switch, so folds could not be managed from there.
    vim.api.nvim_create_autocmd("BufEnter", {
      group = vim.api.nvim_create_augroup("kickstart-treesitter-folds", { clear = true }),
      callback = function(args)
        if vim.api.nvim_get_current_buf() == args.buf then
          sync_window_folds(args.buf)
        end
      end,
    })

    -- Activation may have happened *during* this buffer's FileType event
    -- (FileType trigger), which the autocmd above just missed — attach now.
    local buf = vim.api.nvim_get_current_buf()
    local ft = vim.bo[buf].filetype
    if ft ~= "" then
      on_filetype({ buf = buf, match = ft })
    end

    -- Large-file policy (see `core.largefile`): a buffer that crosses a
    -- threshold loses treesitter; a reload that shrinks it back gets it
    -- again. FileType does not re-fire on a plain reload, so restoration
    -- cannot rely on the autocmd above.
    local largefile = require("core.largefile")
    largefile.on_reduce(drop_treesitter_state)
    largefile.on_restore(function(restored_buf)
      -- Already attached (no-op guard: `on_restore` only runs on a real
      -- large→normal transition, but keep the callback idempotent).
      if vim.b[restored_buf].ts_folds then
        return
      end
      local restored_ft = vim.bo[restored_buf].filetype
      if restored_ft == "" then
        return
      end
      local language = vim.treesitter.language.get_lang(restored_ft)
      if language then
        treesitter_try_attach(restored_buf, language)
      end
    end)
  end,
})

-- vim: ts=2 sts=2 sw=2 et
