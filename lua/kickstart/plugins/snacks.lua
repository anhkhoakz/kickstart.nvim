-- [[ Snacks — workspace UI: dashboard, picker, explorer, notifier, terminal ]]
--  https://github.com/folke/snacks.nvim
--
--  Migrated from Telescope (pickers) and Neo-tree (explorer).
--  All key sequences are preserved 1:1 from the old config; only the
--  implementations changed. Descriptions that named "Telescope" now say "Picker".
--
--  Only modules with distinct value are enabled (see `:checkhealth snacks`).
--  Snacks only loads modules passed to `setup()`, so nothing else activates.
--
--  Eager: the dashboard must be armed before UIEnter and every picker keymap
--  is registered from here.

local plugins = require("core.plugins")

plugins.register("snacks", {
  spec = { "https://github.com/folke/snacks.nvim" },
  setup = function()
    require("snacks").setup({
      -- Dashboard on an empty launch. No `startup` section: it requires
      -- lazy.stats, which does not exist in a vim.pack setup.
      dashboard = {
        sections = {
          { section = "header" },
          { section = "keys", gap = 1, padding = 1 },
          { section = "recent_files", limit = 8, padding = 1 },
          { section = "projects", limit = 8, padding = 1 },
        },
      },
      -- Fuzzy finder. `ui_select = true` (default) also replaces vim.ui.select.
      picker = {
        sources = {
          explorer = {
            -- `\` closes the explorer from inside (same behavior Neo-tree had);
            -- the global `\` mapping below opens/reveals it.
            win = {
              list = {
                keys = { ["\\"] = "close" },
              },
            },
          },
        },
      },
      -- Left-side file explorer. Replaces netrw for `nvim <dir>` (Snacks default).
      explorer = {},
      -- Replaces vim.notify with floating notifications.
      notifier = {},
      -- Replaces vim.ui.input.
      input = {},
      -- Floating/split terminals: `Snacks.terminal()` / `:Snacks terminal`.
      terminal = {},
      -- Git info backing the git pickers (git status, log, branches, diff).
      git = {},
    })

    -- [[ Picker keymaps ]]
    --  Migrated 1:1 from the old Telescope config; sequences unchanged.
    local map = vim.keymap.set

    map("n", "<leader>sh", function()
      Snacks.picker.help()
    end, { desc = "[S]earch [H]elp" })
    map("n", "<leader>sk", function()
      Snacks.picker.keymaps()
    end, { desc = "[S]earch [K]eymaps" })
    map("n", "<leader>sf", function()
      Snacks.picker.files()
    end, { desc = "[S]earch [F]iles" })
    map("n", "<leader>ss", function()
      Snacks.picker()
    end, { desc = "[S]earch [S]elect Picker" })
    map({ "n", "v" }, "<leader>sw", function()
      Snacks.picker.grep_word()
    end, { desc = "[S]earch current [W]ord" })
    map("n", "<leader>sg", function()
      Snacks.picker.grep()
    end, { desc = "[S]earch by [G]rep" })
    map("n", "<leader>sd", function()
      Snacks.picker.diagnostics()
    end, { desc = "[S]earch [D]iagnostics" })
    map("n", "<leader>sr", function()
      Snacks.picker.resume()
    end, { desc = "[S]earch [R]esume" })
    map("n", "<leader>s.", function()
      Snacks.picker.recent()
    end, { desc = "[S]earch Recent Files (\".\" for repeat)" })
    map("n", "<leader>sc", function()
      Snacks.picker.commands()
    end, { desc = "[S]earch [C]ommands" })
    map("n", "<leader><leader>", function()
      Snacks.picker.buffers()
    end, { desc = "[ ] Find existing buffers" })
    map("n", "<leader>/", function()
      Snacks.picker.lines()
    end, { desc = "[/] Fuzzily search in current buffer" })
    map("n", "<leader>s/", function()
      Snacks.picker.grep_buffers()
    end, { desc = "[S]earch [/] in Open Files" })
    map("n", "<leader>sn", function()
      Snacks.picker.files({ cwd = vim.fn.stdpath("config"), follow = true })
    end, { desc = "[S]earch [N]eovim files" })

    -- [[ Git pickers (new) ]]
    --  Added under `<leader>g`, which was unused. Gitsigns hunk mappings
    --  stay on `<leader>h` as before.
    map("n", "<leader>gs", function()
      Snacks.picker.git_status()
    end, { desc = "Git [S]tatus" })
    map("n", "<leader>gl", function()
      Snacks.picker.git_log()
    end, { desc = "Git [L]og" })
    map("n", "<leader>gb", function()
      Snacks.picker.git_branches()
    end, { desc = "Git [B]ranches" })
    map("n", "<leader>gd", function()
      Snacks.picker.git_diff()
    end, { desc = "Git [D]iff (hunks)" })

    -- [[ Explorer ]]
    --  Same `\` entry point as the old Neo-tree mapping. Reveals the current
    --  file in the explorer; opens it if closed. On an unnamed buffer (e.g.
    --  the dashboard) it just opens the explorer.
    map("n", "\\", function()
      if vim.api.nvim_buf_get_name(0) == "" and not Snacks.picker.get({ source = "explorer" })[1] then
        Snacks.explorer()
      else
        Snacks.explorer.reveal()
      end
    end, { desc = "File Explorer", silent = true })

    -- [[ LSP picker keymaps ]]
    --  Migrated 1:1 from the old Telescope LspAttach autocmd.
    --  Note: snacks names document symbols `lsp_symbols` (no
    --  `lsp_document_symbols` source exists).
    vim.api.nvim_create_autocmd("LspAttach", {
      group = vim.api.nvim_create_augroup("snacks-lsp-attach", { clear = true }),
      callback = function(event)
        local buf = event.buf
        local o = { buffer = buf }

        vim.keymap.set("n", "grr", function()
          Snacks.picker.lsp_references()
        end, vim.tbl_extend("force", o, { desc = "[G]oto [R]eferences" }))
        vim.keymap.set("n", "gri", function()
          Snacks.picker.lsp_implementations()
        end, vim.tbl_extend("force", o, { desc = "[G]oto [I]mplementation" }))
        vim.keymap.set("n", "grd", function()
          Snacks.picker.lsp_definitions()
        end, vim.tbl_extend("force", o, { desc = "[G]oto [D]efinition" }))
        vim.keymap.set("n", "gO", function()
          Snacks.picker.lsp_symbols()
        end, vim.tbl_extend("force", o, { desc = "Open Document Symbols" }))
        vim.keymap.set("n", "gW", function()
          Snacks.picker.lsp_workspace_symbols()
        end, vim.tbl_extend("force", o, { desc = "Open Workspace Symbols" }))
        vim.keymap.set("n", "grt", function()
          Snacks.picker.lsp_type_definitions()
        end, vim.tbl_extend("force", o, { desc = "[G]oto [T]ype Definition" }))
      end,
    })
  end,
})

-- vim: ts=2 sts=2 sw=2 et
