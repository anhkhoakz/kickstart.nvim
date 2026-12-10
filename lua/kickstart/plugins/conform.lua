-- [[ Formatting ]]
-- Which formatters run (and for which filetypes) comes from the language
-- catalog (`lua/catalog.lua`); this module only wires it into conform.
--
-- Eager: conform's setup cost is small and format-on-save must be armed
-- before the first write of any buffer (including never-read new files).

local plugins = require("core.plugins")

plugins.register("conform", {
  spec = { "https://github.com/stevearc/conform.nvim" },
  setup = function()
    local catalog = require("catalog")
    local format_filetypes = catalog.format_filetypes()
    local formatters = catalog.formatters_by_ft()

    require("conform").setup({
      notify_on_error = false,
      format_on_save = function(bufnr)
        -- Opt-in per language profile (catalog `format_on_save = true`) and only
        -- when an external formatter is actually configured for the filetype —
        -- LSP formatting stays available through <leader>f instead.
        local filetype = vim.bo[bufnr].filetype
        if format_filetypes[filetype] and formatters[filetype] then
          return { timeout_ms = 500 }
        else
          return nil
        end
      end,
      default_format_opts = {
        -- Use external formatters if configured below, otherwise use LSP formatting.
        -- Set to `false` to disable LSP formatting entirely.
        lsp_format = "fallback",
      },
      -- Formatter lists come from the catalog. Conform also supports sequential
      -- formatters and `stop_after_first`, e.g.:
      --   python = { "isort", "black" },
      --   javascript = { "prettierd", "prettier", stop_after_first = true },

      formatters_by_ft = formatters,
    })

    vim.keymap.set({ "n", "v" }, "<leader>f", function()
      require("conform").format({ async = true })
    end, { desc = "[F]ormat buffer" })
  end,
})

-- vim: ts=2 sts=2 sw=2 et
