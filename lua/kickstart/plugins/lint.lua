-- Linting
--
-- The plugin is registered here but NOT required (not sourced) until the
--  first write — no lint machinery is loaded during startup.

vim.pack.add({ "https://github.com/mfussenegger/nvim-lint" })

local configured = false
local function try_lint()
  local lint = require("lint")
  if not configured then
    configured = true
    -- Which linters run comes from the language catalog (`lua/catalog.lua`).
    lint.linters_by_ft = require("catalog").linters_by_ft()
  end
  -- Only run the linter in buffers that you can modify in order to
  -- avoid superfluous noise, notably within the handy LSP pop-ups that
  -- describe the hovered symbol using Markdown.
  if vim.bo.modifiable then
    lint.try_lint()
  end
end

-- Run linting asynchronously AFTER writes only:
--  - not on buffer entry (BufEnter), and
--  - not on every insert-mode exit (InsertLeave),
-- as required by the performance plan (§7 Linting).
local lint_augroup = vim.api.nvim_create_augroup("lint", { clear = true })
vim.api.nvim_create_autocmd("BufWritePost", {
  group = lint_augroup,
  callback = try_lint,
})
