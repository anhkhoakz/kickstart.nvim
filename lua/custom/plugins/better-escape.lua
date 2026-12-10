-- better-escape.nvim — escape insert mode with a fast key sequence.
--
-- Deferred to the first InsertEnter: it only maps insert-mode sequences, so
-- the mappings are registered before the user can type anything.

local plugins = require("core.plugins")

plugins.register("better-escape", {
  spec = { "https://github.com/max397574/better-escape.nvim" },
  events = { "InsertEnter" },
  setup = function()
    require("better_escape").setup({})
  end,
})
