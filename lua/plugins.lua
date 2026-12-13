-- Plugin lifecycle orchestrator (plan §4 — plugin registry).
--
-- Every module below registers its *descriptors* with `core.plugins` at
-- import: pure metadata (specs, setup function, triggers) — no plugin
-- requires, keymaps, or autocmds run at import time. The registry then:
--
--   1. `flush()` — one `vim.pack.add(..., { load = false })` for all specs.
--   2. `wire()`  — activates eager descriptors in registration order and
--      registers triggers (events / filetypes / keys / cmds) for deferred ones.
--
-- Order matters only where a descriptor declares `deps`; otherwise the
-- registration order below is preserved for eager activation.

-- Language catalog profiles (built-in + optional `lua/custom/languages.lua`):
-- must be registered before the tooling modules below read the catalog.
require("languages")

local plugins = require("core.plugins")

require("kickstart.plugins.guess-indent")
require("kickstart.plugins.gitsigns")
require("kickstart.plugins.which-key")
require("kickstart.plugins.colorscheme")
require("kickstart.plugins.todo-comments")
require("kickstart.plugins.mini")
require("kickstart.plugins.snacks")
require("kickstart.plugins.lspconfig")
require("kickstart.plugins.conform")
require("kickstart.plugins.blink-cmp")
require("kickstart.plugins.treesitter")
require("kickstart.plugins.debug")
require("kickstart.plugins.indent_line")
require("kickstart.plugins.lint")
require("kickstart.plugins.autopairs")

-- User extensions: explicit requires (no directory scan) — see
-- `lua/custom/plugins/init.lua` for the extension contract.
require("custom.plugins")

-- Large-file policy: its BufReadPre/BufReadPost/BufWritePost gates must
-- exist before any descriptor activates on the read path, so they run
-- before the feature handlers they guard (treesitter, gitsigns, lint).
require("core.largefile").setup()

plugins.wire()
