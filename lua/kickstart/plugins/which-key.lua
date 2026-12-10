-- Useful plugin to show you pending keybinds.
--
-- Deferred to VimEnter: our handler is registered during init, so it runs
-- before which-key's own plugin/ file timer (500 ms) would call setup() with
-- defaults — the delay/icons/spec configuration below always wins.

local plugins = require("core.plugins")

plugins.register("which-key", {
  spec = { "https://github.com/folke/which-key.nvim" },
  events = { "VimEnter" },
  setup = function()
    require("which-key").setup({
      -- Delay between pressing a key and opening which-key (milliseconds)
      delay = 0,
      icons = { mappings = vim.g.have_nerd_font },
      -- Document existing key chains
      spec = {
        { "<leader>s", group = "[S]earch", mode = { "n", "v" } },
        { "<leader>g", group = "Git", mode = { "n", "v" } },
        { "<leader>t", group = "[T]oggle" },
        { "<leader>h", group = "Git [H]unk", mode = { "n", "v" } }, -- Enable gitsigns recommended keymaps first
        { "gr", group = "LSP Actions", mode = { "n" } },
      },
    })
  end,
})

-- vim: ts=2 sts=2 sw=2 et
