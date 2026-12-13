-- Here is a more advanced configuration example that passes options to `gitsigns.nvim`
--
-- See `:help gitsigns` to understand what each configuration key does.
-- Adds git related signs to the gutter, as well as utilities for managing changes
--
-- Deferred to the first buffer read and kept off 'runtimepath' until then
-- (`defer_register`): gitsigns' own plugin/ file runs `require('gitsigns').setup()`
-- with no config, which costs ~3 ms of startup. It only registers autocmds;
-- the real configuration is built by our setup below, which the registry runs
-- immediately after — still before the buffer's BufReadPost attaches signs.
-- `BufWritePost` covers buffers created without a read (`:enew` then `:w`).
--
-- Attachment goes through the centralized large-file policy (see
-- `core.largefile`): gitsigns has no per-buffer filter of its own, so
-- `auto_attach = false` keeps its own attach autocmds quiet and the gate
-- below replays the very same triggers through the policy.

local plugins = require("core.plugins")

plugins.register("gitsigns", {
  spec = { "https://github.com/lewis6991/gitsigns.nvim" },
  defer_register = true,
  events = { "BufReadPre", "BufNewFile", "BufWritePost" },
  setup = function()
    local gitsigns = require("gitsigns")
    local largefile = require("core.largefile")

    -- gitsigns' attach triggers, replayed through the large-file gate.
    -- Registered in a group of its own so gitsigns' internal autocmds stay
    -- untouched. `vimgrep_running` mirrors gitsigns' own guard: buffers
    -- created while a vimgrep populates the quickfix list are not attached.
    local vimgrep_running = false
    local gate = vim.api.nvim_create_augroup("gitsigns-largefile-gate", { clear = true })
    vim.api.nvim_create_autocmd({ "BufFilePost", "BufRead", "BufNewFile", "BufWritePost" }, {
      group = gate,
      desc = "Gitsigns: attach (large-file gated)",
      callback = function(args)
        if vimgrep_running or largefile.is_large(args.buf) then
          return
        end
        gitsigns.attach({ bufnr = args.buf, trigger = args.event })
      end,
    })
    vim.api.nvim_create_autocmd({ "QuickFixCmdPre", "QuickFixCmdPost" }, {
      group = gate,
      pattern = "*vimgrep*",
      desc = "Gitsigns: disable attach during vimgrep",
      callback = function(args)
        vimgrep_running = args.event == "QuickFixCmdPre"
      end,
    })

    gitsigns.setup({
      -- Attach is gated above instead of by gitsigns' own autocmds.
      auto_attach = false,
      signs = {
        add = { text = "+" }, ---@diagnostic disable-line: missing-fields
        change = { text = "~" }, ---@diagnostic disable-line: missing-fields
        delete = { text = "_" }, ---@diagnostic disable-line: missing-fields
        topdelete = { text = "‾" }, ---@diagnostic disable-line: missing-fields
        changedelete = { text = "~" }, ---@diagnostic disable-line: missing-fields
      },
      -- gitsigns.nvim's recommended keymaps:
      on_attach = function(bufnr)
        -- Navigation
        vim.keymap.set("n", "]c", function()
          if vim.wo.diff then
            vim.cmd.normal({ "]c", bang = true })
          else
            gitsigns.nav_hunk("next")
          end
        end, { desc = "Jump to next git [c]hange", buf = bufnr })

        vim.keymap.set("n", "[c", function()
          if vim.wo.diff then
            vim.cmd.normal({ "[c", bang = true })
          else
            gitsigns.nav_hunk("prev")
          end
        end, { desc = "Jump to previous git [c]hange", buf = bufnr })

        -- Visual mode actions
        vim.keymap.set("v", "<leader>hs", function()
          gitsigns.stage_hunk({ vim.fn.line("."), vim.fn.line("v") })
        end, { desc = "git [s]tage hunk", buf = bufnr })
        vim.keymap.set("v", "<leader>hr", function()
          gitsigns.reset_hunk({ vim.fn.line("."), vim.fn.line("v") })
        end, { desc = "git [r]eset hunk", buf = bufnr })
        -- Normal mode actions
        vim.keymap.set("n", "<leader>hs", gitsigns.stage_hunk, { desc = "git [s]tage hunk", buf = bufnr })
        vim.keymap.set("n", "<leader>hr", gitsigns.reset_hunk, { desc = "git [r]eset hunk", buf = bufnr })
        vim.keymap.set("n", "<leader>hS", gitsigns.stage_buffer, { desc = "git [S]tage buffer", buf = bufnr })
        vim.keymap.set("n", "<leader>hR", gitsigns.reset_buffer, { desc = "git [R]eset buffer", buf = bufnr })
        vim.keymap.set("n", "<leader>hp", gitsigns.preview_hunk, { desc = "git [p]review hunk", buf = bufnr })
        vim.keymap.set(
          "n",
          "<leader>hi",
          gitsigns.preview_hunk_inline,
          { desc = "git preview hunk [i]nline", buf = bufnr }
        )
        vim.keymap.set("n", "<leader>hb", function()
          gitsigns.blame_line({ full = true })
        end, { desc = "git [b]lame line", buf = bufnr })
        vim.keymap.set("n", "<leader>hd", gitsigns.diffthis, { desc = "git [d]iff against index", buf = bufnr })
        vim.keymap.set("n", "<leader>hD", function()
          gitsigns.diffthis("~")
        end, { desc = "git [D]iff against last commit", buf = bufnr })
        vim.keymap.set("n", "<leader>hQ", function()
          gitsigns.setqflist("all")
        end, { desc = "git hunk [Q]uickfix list (all files in repo)", buf = bufnr })
        vim.keymap.set(
          "n",
          "<leader>hq",
          gitsigns.setqflist,
          { desc = "git hunk [q]uickfix list (all changes in this file)", buf = bufnr }
        )
        -- Toggles
        vim.keymap.set(
          "n",
          "<leader>tb",
          gitsigns.toggle_current_line_blame,
          { desc = "[T]oggle git show [b]lame line", buf = bufnr }
        )
        vim.keymap.set(
          "n",
          "<leader>tw",
          gitsigns.toggle_word_diff,
          { desc = "[T]oggle git intra-line [w]ord diff", buf = bufnr }
        )
        -- Text object
        vim.keymap.set({ "o", "x" }, "ih", gitsigns.select_hunk, { desc = "text object [i]nside [h]unk", buf = bufnr })
      end,
    })

    -- With `auto_attach = false` gitsigns skips its own "attach to already
    -- open buffers" pass — replay it through the gate so activation from a
    -- `BufWritePost`/`BufNewFile` trigger (whose event has already passed
    -- by the time this setup runs) still attaches the current buffer.
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(buf) and vim.api.nvim_buf_get_name(buf) ~= "" and not largefile.is_large(buf) then
        gitsigns.attach({ bufnr = buf, trigger = "setup" })
      end
    end

    -- A buffer that crosses a threshold mid-session loses its signs; if it
    -- shrinks back below it, the gate above re-attaches it on the next
    -- read/write (no separate restore callback needed).
    largefile.on_reduce(function(buf)
      gitsigns.detach(buf)
    end)
  end,
})

-- vim: ts=2 sts=2 sw=2 et
