-- Add indentation guides even on blank lines (indent-blankline)
--
-- Deferred to the first BufReadPre, before any buffer is read. The plugin
-- itself stays on 'runtimepath': indent-blankline ships an
-- `after/plugin/commands.lua` (which `require`s the plugin, ~3 ms) that
-- `vim.pack.add` will only source once `v:vim_did_enter` is set — dropping it
-- from the startup flush would silently lose `:IBL*` on a cold `nvim <file>`.

local plugins = require("core.plugins")

plugins.register("indent-blankline", {
  spec = { "https://github.com/lukas-reineke/indent-blankline.nvim" },
  events = { "BufReadPre" },
  setup = function()
    require("ibl").setup({})
  end,
})

-- vim: ts=2 sts=2 sw=2 et
