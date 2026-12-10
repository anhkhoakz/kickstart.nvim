-- debug.lua
--
-- DAP configuration, scoped by the language catalog (`lua/catalog.lua`):
-- adapters are installed and integrations loaded only for profiles that
-- declare a `dap` adapter, and the whole stack stays dormant until a
-- debugging mapping is used.

-- DAP is useful but relatively expensive to initialize.  Keep it dormant until
-- a debugging mapping is used, so normal editing does not pay its startup cost.
-- `defer_register = true` keeps the specs out of the startup flush entirely:
-- `vim.pack.add` runs on first activation, so none of the DAP-related plugins
-- are on 'runtimepath' (or have their plugin/ files sourced) at startup.
-- The `keys` trigger maps each debugging key to load the plugin, then replays
-- the key so the real mapping below handles it.

local plugins = require("core.plugins")

-- Specs are computed from the catalog at import (metadata only): the DAP
-- integration plugin joins the list only while a profile declares it.
local dap_adapters = require("catalog").dap_adapters()
local spec = {
  "https://github.com/mfussenegger/nvim-dap",
  "https://github.com/rcarriga/nvim-dap-ui",
  "https://github.com/nvim-neotest/nvim-nio",
  "https://github.com/mason-org/mason.nvim",
  "https://github.com/jay-babu/mason-nvim-dap.nvim",
}
if vim.tbl_contains(dap_adapters, "delve") then
  spec[#spec + 1] = "https://github.com/leoluz/nvim-dap-go"
end

local did_setup = false
local function setup_debug()
  if did_setup then
    return
  end
  did_setup = true

  local integrations = {}
  if vim.tbl_contains(dap_adapters, "delve") then
    integrations.delve = function()
      require("dap-go").setup({
        delve = {
          detached = true,
        },
      })
    end
  end

  local dap = require("dap")
  local dapui = require("dapui")

  require("mason-nvim-dap").setup({
    -- Makes a best effort to setup the various debuggers with
    -- reasonable debug configurations
    automatic_installation = true,

    -- You can provide additional configuration to the handlers,
    -- see mason-nvim-dap README for more information
    handlers = {},

    -- Adapters to make sure are available, straight from the language
    -- catalog (declare them on a profile's `dap` field). Install missing
    -- ones up front with `:Tools install <profile>` if you prefer.
    ensure_installed = dap_adapters,
  })

  -- Dap UI setup
  -- For more information, see |:help nvim-dap-ui|
  ---@diagnostic disable-next-line: missing-fields
  dapui.setup({
    -- Set icons to characters that are more likely to work in every terminal.
    --    Feel free to remove or use ones that you like more! :)
    --    Don't feel like these are good choices.
    icons = { expanded = "▾", collapsed = "▸", current_frame = "*" },
    ---@diagnostic disable-next-line: missing-fields
    controls = {
      icons = {
        pause = "⏸",
        play = "▶",
        step_into = "⏎",
        step_over = "⏭",
        step_out = "⏮",
        step_back = "b",
        run_last = "▶▶",
        terminate = "⏹",
        disconnect = "⏏",
      },
    },
  })

  -- Change breakpoint icons
  vim.api.nvim_set_hl(0, "DapBreak", { fg = "#e51400" })
  vim.api.nvim_set_hl(0, "DapStop", { fg = "#ffcc00" })
  local breakpoint_icons = vim.g.have_nerd_font
      and {
        Breakpoint = "",
        BreakpointCondition = "",
        BreakpointRejected = "",
        LogPoint = "",
        Stopped = "",
      }
    or { Breakpoint = "●", BreakpointCondition = "⊜", BreakpointRejected = "⊘", LogPoint = "◆", Stopped = "⭔" }
  for type, icon in pairs(breakpoint_icons) do
    local tp = "Dap" .. type
    local hl = (type == "Stopped") and "DapStop" or "DapBreak"
    vim.fn.sign_define(tp, { text = icon, texthl = hl, numhl = hl })
  end

  dap.listeners.after.event_initialized["dapui_config"] = dapui.open
  dap.listeners.before.event_terminated["dapui_config"] = dapui.close
  dap.listeners.before.event_exited["dapui_config"] = dapui.close

  -- Language-scoped adapter integrations from the catalog.
  for _, adapter in ipairs(dap_adapters) do
    local setup = integrations[adapter]
    if setup then
      setup()
    end
  end

  -- Basic debugging keymaps, feel free to change to your liking!
  vim.keymap.set("n", "<F5>", function()
    setup_debug()
    require("dap").continue()
  end, { desc = "Debug: Start/Continue" })
  vim.keymap.set("n", "<F1>", function()
    setup_debug()
    require("dap").step_into()
  end, { desc = "Debug: Step Into" })
  vim.keymap.set("n", "<F2>", function()
    setup_debug()
    require("dap").step_over()
  end, { desc = "Debug: Step Over" })
  vim.keymap.set("n", "<F3>", function()
    setup_debug()
    require("dap").step_out()
  end, { desc = "Debug: Step Out" })
  vim.keymap.set("n", "<leader>b", function()
    setup_debug()
    require("dap").toggle_breakpoint()
  end, { desc = "Debug: Toggle Breakpoint" })
  vim.keymap.set("n", "<leader>B", function()
    setup_debug()
    require("dap").set_breakpoint(vim.fn.input("Breakpoint condition: "))
  end, { desc = "Debug: Set Breakpoint" })
  -- Toggle to see last session result. Without this, you can't see session output in case of unhandled exception.
  vim.keymap.set("n", "<F7>", function()
    setup_debug()
    require("dapui").toggle()
  end, { desc = "Debug: See last session result." })
end

plugins.register("debug", {
  spec = spec,
  defer_register = true,
  keys = {
    { "n", "<F5>" },
    { "n", "<F1>" },
    { "n", "<F2>" },
    { "n", "<F3>" },
    { "n", "<F7>" },
    { "n", "<leader>b" },
    { "n", "<leader>B" },
  },
  setup = function()
    setup_debug()
  end,
})
