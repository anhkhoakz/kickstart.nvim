-- Linting
--
-- Eager but cheap: this module only registers the BufWritePost autocmd —
-- nvim-lint itself is required on the FIRST write, so no lint machinery is
-- loaded during startup (plan 3 / plan §7).

local plugins = require("core.plugins")

plugins.register("lint", {
  spec = { "https://github.com/mfussenegger/nvim-lint" },
  setup = function()
    local configured = false
    local function try_lint(args)
      local lint = require("lint")
      if not configured then
        configured = true
        -- Which linters run comes from the language catalog (`lua/catalog.lua`).
        lint.linters_by_ft = require("catalog").linters_by_ft()
      end
      -- Only run the linter in buffers that you can modify in order to
      -- avoid superfluous noise, notably within the handy LSP pop-ups that
      -- describe the hovered symbol using Markdown. Large buffers skip
      -- linting entirely (centralized policy — see `core.largefile`).
      if vim.bo[args.buf].modifiable and not require("core.largefile").is_large(args.buf) then
        lint.try_lint()
      end
    end

    -- Run linting asynchronously AFTER writes only:
    --  - not on buffer entry (BufEnter),
    --  - not on every insert-mode exit (InsertLeave),
    -- as required by the performance plan (§7 Linting).
    local lint_augroup = vim.api.nvim_create_augroup("lint", { clear = true })
    vim.api.nvim_create_autocmd("BufWritePost", {
      group = lint_augroup,
      callback = try_lint,
    })
  end,
})

-- vim: ts=2 sts=2 sw=2 et
