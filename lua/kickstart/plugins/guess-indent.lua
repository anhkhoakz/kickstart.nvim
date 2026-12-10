-- [[ Guess indent ]]
--
-- Automatically detects the indentation of a file when it is read.
-- Deferred to the first BufReadPre so the detection autocmds exist before
-- any buffer content arrives.

local plugins = require("core.plugins")

plugins.register("guess-indent", {
  spec = { "https://github.com/NMAC427/guess-indent.nvim" },
  events = { "BufReadPre" },
  setup = function()
    require("guess-indent").setup({})
  end,
})

-- vim: ts=2 sts=2 sw=2 et
