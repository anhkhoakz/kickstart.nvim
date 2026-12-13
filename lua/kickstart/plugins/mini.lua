-- [[ mini.nvim ]]
--  A collection of various small independent plugins/modules
--
--  Eager: the statusline and the icon layer back every other UI plugin, and
--  mini.ai/surround attach buffer-local behavior used from the first edit.

local plugins = require("core.plugins")

plugins.register("mini", {
  spec = { "https://github.com/nvim-mini/mini.nvim" },
  setup = function()
    -- If a nerd font is available, load the icons module for pretty icons in various plugins.
    if vim.g.have_nerd_font then
      require("mini.icons").setup()
    end

    -- Better Around/Inside textobjects
    --
    -- Examples:
    --  - va)  - [V]isually select [A]round [)]paren
    --  - yiiq - [Y]ank [I]nside [I]+1 [Q]uote
    --  - ci'  - [C]hange [I]nside [']quote
    require("mini.ai").setup({
      -- NOTE: Avoid conflicts with the built-in incremental selection mappings on
      -- Neovim>=0.12 (see `:help treesitter-incremental-selection`)
      mappings = {
        around_next = "aa",
        inside_next = "ii",
      },
      n_lines = 500,
    })

    -- Add/delete/replace surroundings (brackets, quotes, etc.)
    --
    -- - saiw) - [S]urround [A]dd [I]nner [W]ord [)]Paren
    -- - sd'   - [S]urround [D]elete [']quotes
    -- - sr)'  - [S]urround [R]eplace [)] [']
    require("mini.surround").setup()

    -- Simple and easy statusline.
    --  You could remove this setup call if you don't like it,
    --  and try some other statusline plugin
    local statusline = require("mini.statusline")
    -- Set `use_icons` to true if you have a Nerd Font
    statusline.setup({ use_icons = vim.g.have_nerd_font })

    -- You can configure sections in the statusline by overriding their
    -- default behavior. For example, here we set the section for
    -- cursor location to LINE:COLUMN
    ---@diagnostic disable-next-line: duplicate-set-field
    statusline.section_location = function()
      return "%2l:%-2v"
    end

    -- ... and there is more!
    --  Check out: https://github.com/nvim-mini/mini.nvim

    -- Buffer-local large-file indicator (see `core.largefile`): appended to
    -- the file-info section only while the *current* buffer is large, so a
    -- normal buffer never shows it and the text always describes the buffer
    -- the statusline is reporting on.
    local fileinfo = statusline.section_fileinfo
    ---@diagnostic disable-next-line: duplicate-set-field
    statusline.section_fileinfo = function(args)
      local info = fileinfo(args)
      local reduced = vim.b.largefile_reduced
      if not reduced then
        return info
      end
      local tag = ("[large: %s]"):format(table.concat(reduced, ", "))
      return info ~= "" and (info .. " " .. tag) or tag
    end
  end,
})

-- vim: ts=2 sts=2 sw=2 et
