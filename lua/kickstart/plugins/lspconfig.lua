-- [[ LSP Configuration ]]
-- Brief aside: **What is LSP?**
--
-- LSP is an initialism you've probably heard, but might not understand what it is.
--
-- LSP stands for Language Server Protocol. It's a protocol that helps editors
-- and language tooling communicate in a standardized fashion.
--
-- In general, you have a "server" which is some tool built to understand a particular
-- language (such as `gopls`, `lua_ls`, `rust_analyzer`, etc.). These Language Servers
-- (sometimes called LSP servers, but that's kind of like ATM Machine) are standalone
-- processes that communicate with some "client" - in this case, Neovim!
--
-- LSP provides Neovim with features like:
--  - Go to definition
--  - Find references
--  - Autocompletion
--  - Symbol Search
--  - and more!
--
-- Thus, Language Servers are external tools that must be installed separately from
-- Neovim. This is where `mason` and related plugins come into play.
--
-- If you're wondering about lsp vs treesitter, you can check out the wonderfully
-- and elegantly composed help section, `:help lsp-vs-treesitter`

local plugins = require("core.plugins")
local catalog = require("catalog")

-- WHICH servers are enabled comes from the language catalog
--  (`lua/languages.lua`, extendable via `lua/custom/languages.lua`) — add or
--  remove servers there, not here. This table only carries per-server
--  configuration overrides; see `:help lsp-config` for available keys.
---@type table<string, vim.lsp.Config>
local servers = {
  -- Special Lua Config, as recommended by neovim help docs
  lua_ls = {
    on_init = function(client)
      client.server_capabilities.documentFormattingProvider = false -- Disable formatting (formatting is done by stylua)

      if client.workspace_folders then
        local path = client.workspace_folders[1].name
        if
          path ~= vim.fn.stdpath("config")
          and (vim.uv.fs_stat(path .. "/.luarc.json") or vim.uv.fs_stat(path .. "/.luarc.jsonc"))
        then
          return
        end
      end

      local current_settings = client.config.settings --[[@as lspconfig.settings.lua_ls]]
      client.config.settings.Lua = vim.tbl_deep_extend("force", current_settings.Lua, {
        runtime = {
          version = "LuaJIT",
          path = { "lua/?.lua", "lua/?/init.lua" },
        },
        workspace = {
          checkThirdParty = false,
          -- Index ONLY Neovim's own runtime (provides `vim.*` API completion via
          --  $VIMRUNTIME/lua/vim/_meta). The previous value,
          --  `vim.api.nvim_get_runtime_file('', true)`, indexed every file of
          --  every plugin (~tens of MB of sources) and delayed the first usable
          --  completion by 10+ seconds. To get plugin API completion in a
          --  project, add an explicit `.luarc.json` with the paths you want.
          library = { vim.env.VIMRUNTIME },
        },
      })
    end,
    ---@type lspconfig.settings.lua_ls
    settings = {
      Lua = {
        format = { enable = false }, -- Disable formatting (formatting is done by stylua)
        completion = {
          callSnippet = "Replace",
        },
        diagnostics = {
          globals = { "vim" },
        },
      },
    },
  },
}

-- mason-lspconfig's map from nvim-lspconfig server names to mason.nvim
-- package names (e.g. lua_ls <-> lua-language-server). Only tool management
-- needs it (`:Tools`, `:MasonTools*`, the ensure list) — never the first
-- buffer — so it is filled lazily on first use instead of during startup.
local lspconfig_to_package = {}

---@return table<string, string> lspconfig server name -> mason package name
local function package_map()
  if next(lspconfig_to_package) == nil then
    local ok, mlsp = pcall(require, "mason-lspconfig")
    if ok then
      lspconfig_to_package = mlsp.get_mappings().lspconfig_to_package or {}
    end
  end
  return lspconfig_to_package
end

---Every catalog tool package (formatters, linters, DAP adapters) plus the
---mason package behind each catalog LSP server. Nothing is installed or
---checked at startup; install or update explicitly with `:MasonToolsInstall`
---/ `:MasonToolsUpdate` (whole list), `:Tools install|update [profile]` (per
---profile), or manage tools via `:Mason` (press `g?` for help in that menu).
---@return string[]
local function build_ensure_installed()
  local seen, ensure_installed = {}, {}
  local function add_tool(package_name)
    if package_name and not seen[package_name] then
      seen[package_name] = true
      ensure_installed[#ensure_installed + 1] = package_name
    end
  end
  for _, package_name in ipairs(catalog.mason_packages()) do
    add_tool(package_name)
  end
  for _, server in ipairs(catalog.lsp_servers()) do
    add_tool(package_map()[server])
  end
  for _, adapter in ipairs(catalog.dap_adapters()) do
    add_tool(adapter)
  end
  return ensure_installed
end

---@param profile CatalogProfile
---@return string[] mason packages backing this profile (tools + LSP + DAP)
local function profile_tools(profile)
  local tools, claimed = {}, {}
  local function add(item)
    if item and not claimed[item] then
      claimed[item] = true
      tools[#tools + 1] = item
    end
  end
  for _, item in ipairs(profile.mason or {}) do
    add(item)
  end
  for _, server in ipairs(profile.lsp or {}) do
    add(package_map()[server])
  end
  for _, item in ipairs(profile.dap or {}) do
    add(item)
  end
  return tools
end

local function matching(list, prefix)
  return vim.tbl_filter(function(item)
    return item:sub(1, #prefix) == prefix
  end, list)
end

local tool_actions = { "status", "install", "update" }

local function tools_complete(arglead, cmdline, cursorpos)
  -- Count only completed words: drop the trailing whitespace so a trailing
  -- empty element does not shift the depth of the word being completed.
  local prefix = cmdline:sub(1, cursorpos - 1):gsub("%s+$", "")
  local words = vim.split(prefix, "%s+")
  local depth = #words - 1
  if depth == 0 then
    return matching(tool_actions, arglead)
  elseif depth == 1 then
    if vim.tbl_contains(tool_actions, words[2]) then
      local names = {}
      for _, profile in ipairs(catalog.list()) do
        names[#names + 1] = profile.name
      end
      return matching(names, arglead)
    end
    return matching(tool_actions, arglead)
  end
  return {}
end

---@param profiles CatalogProfile[]
local function tools_status(profiles)
  local registry = require("mason-registry")
  local lines = {}
  for _, profile in ipairs(profiles) do
    local parts = {}
    for _, package_name in ipairs(profile_tools(profile)) do
      local ok, package = pcall(registry.get_package, package_name)
      if not ok then
        parts[#parts + 1] = package_name .. " (not in mason registry)"
      elseif package:is_installed() then
        parts[#parts + 1] = package_name .. " [ok]"
      else
        parts[#parts + 1] = package_name .. " [missing]"
      end
    end
    lines[#lines + 1] = profile.name .. ": " .. (#parts > 0 and table.concat(parts, ", ") or "no tools")
  end
  vim.notify(table.concat(lines, "\n"))
end

---@param profiles CatalogProfile[]
local function tools_install(profiles)
  local registry = require("mason-registry")
  local queued = {}
  for _, profile in ipairs(profiles) do
    for _, package_name in ipairs(profile_tools(profile)) do
      local ok, package = pcall(registry.get_package, package_name)
      if ok and not queued[package_name] and not package:is_installed() then
        queued[package_name] = true
        package:install()
      end
    end
  end
  local names = vim.tbl_keys(queued)
  table.sort(names)
  if #names == 0 then
    vim.notify("Tools: all tools already installed")
  else
    vim.notify("Tools: installing " .. table.concat(names, ", "))
  end
end

---@param profiles CatalogProfile[]
local function tools_update(profiles)
  local registry = require("mason-registry")
  local outdated, current, checked = {}, {}, {}
  for _, profile in ipairs(profiles) do
    for _, package_name in ipairs(profile_tools(profile)) do
      if not checked[package_name] then
        local ok, package = pcall(registry.get_package, package_name)
        if ok and package:is_installed() then
          checked[package_name] = true
          local latest, installed = package:get_latest_version(), package:get_installed_version()
          if latest and installed and latest ~= installed then
            outdated[#outdated + 1] = package_name
            package:install({ version = latest })
          else
            current[#current + 1] = package_name
          end
        end
      end
    end
  end
  if #outdated == 0 then
    vim.notify("Tools: " .. #current .. " installed tool(s) already up to date")
  else
    table.sort(outdated)
    vim.notify("Tools: updating " .. table.concat(outdated, ", "))
  end
end

local tool_handlers = { status = tools_status, install = tools_install, update = tools_update }

---@param action string
---@param profiles CatalogProfile[]
local function run_tools(action, profiles)
  local handler = tool_handlers[action]
  if not handler then
    vim.notify("Tools: unknown action '" .. action .. "' (use status, install or update)", vim.log.levels.ERROR)
    return
  end
  handler(profiles)
end

---@param cmd table
local function tools_command(cmd)
  local action = cmd.fargs[1] or "status"
  local profiles
  if cmd.fargs[2] then
    local profile = catalog.get(cmd.fargs[2])
    if not profile then
      vim.notify("Tools: unknown profile '" .. cmd.fargs[2] .. "'", vim.log.levels.ERROR)
      return
    end
    profiles = { profile }
  else
    profiles = catalog.list()
  end
  run_tools(action, profiles)
end

-- [[ Descriptors ]]

-- Useful status updates for LSP.
plugins.register("fidget", {
  spec = { "https://github.com/j-hui/fidget.nvim" },
  events = { "LspAttach" },
  setup = function()
    require("fidget").setup({})
  end,
})

plugins.register("lsp", {
  spec = { "https://github.com/neovim/nvim-lspconfig" },
  setup = function()
    -- Clear document highlights and buffer-local autocmds when a client
    -- detaches. Registered ONCE here (not from inside LspAttach) so exactly one
    -- handler exists no matter how many buffers have attached.
    local highlight_augroup = vim.api.nvim_create_augroup("kickstart-lsp-highlight", { clear = false })
    vim.api.nvim_create_autocmd("LspDetach", {
      group = vim.api.nvim_create_augroup("kickstart-lsp-detach", { clear = true }),
      callback = function(event)
        -- Clear the detached buffer's own highlights (not the current buffer's)
        -- and remove its CursorHold/CursorMoved autocmds.
        vim.lsp.util.buf_clear_references(event.buf)
        vim.api.nvim_clear_autocmds({
          group = highlight_augroup,
          buffer = event.buf,
        })
      end,
    })

    --  This function gets run when an LSP attaches to a particular buffer.
    --    That is to say, every time a new file is opened that is associated with
    --    an lsp (for example, opening `main.rs` is associated with `rust_analyzer`) this
    --    function will be executed to configure the current buffer
    vim.api.nvim_create_autocmd("LspAttach", {
      group = vim.api.nvim_create_augroup("kickstart-lsp-attach", { clear = true }),
      callback = function(event)
        -- NOTE: Remember that Lua is a real programming language, and as such it is possible
        -- to define small helper and utility functions so you don't have to repeat yourself.
        --
        -- In this case, we create a function that lets us more easily define mappings specific
        -- for LSP related items. It sets the mode, buffer and description for us each time.
        local map = function(keys, func, desc, mode)
          mode = mode or "n"
          vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = "LSP: " .. desc })
        end

        local client = vim.lsp.get_client_by_id(event.data.client_id)

        --- Capability-aware check: only wire what this client can actually do,
        --- so servers without a capability keep their default behavior.
        ---@param method string
        ---@return boolean
        local function supports(method)
          return client ~= nil and client:supports_method(method, event.buf)
        end

        if supports("textDocument/rename") then
          -- Rename the variable under your cursor.
          --  Most Language Servers support renaming across files, etc.
          map("grn", vim.lsp.buf.rename, "[R]e[n]ame")
        end

        if supports("textDocument/codeAction") then
          -- Execute a code action, usually your cursor needs to be on top of an error
          -- or a suggestion from your LSP for this to activate.
          map("gra", vim.lsp.buf.code_action, "[G]oto Code [A]ction", { "n", "x" })
        end

        if supports("textDocument/declaration") then
          -- WARN: This is not Goto Definition, this is Goto Declaration.
          --  For example, in C this would take you to the header.
          map("grD", vim.lsp.buf.declaration, "[G]oto [D]eclaration")
        end

        -- The following autocmds highlight references of the word under your
        -- cursor when it rests there for a little while.
        --    See `:help CursorHold` for information about when this is executed
        --
        -- When you move your cursor, the highlights will be cleared (the second
        -- autocmd). The `highlight_augroup` is created once per activation.

        -- Document highlight
        if supports("textDocument/documentHighlight") then
          vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
            buffer = event.buf,
            group = highlight_augroup,
            callback = vim.lsp.buf.document_highlight,
          })

          vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
            buffer = event.buf,
            group = highlight_augroup,
            callback = vim.lsp.buf.clear_references,
          })
        end

        -- Automatic LSP hover documentation
        if supports("textDocument/hover") then
          vim.api.nvim_create_autocmd("CursorHold", {
            buffer = event.buf,
            group = highlight_augroup,
            callback = function()
              if vim.fn.expand("<cword>") ~= "" then
                vim.lsp.buf.hover({
                  border = "rounded",
                  silent = true,
                })
              end
            end,
          })
        end

        -- The following code creates a keymap to toggle inlay hints in your
        -- code, if the language server you are using supports them
        --
        -- This may be unwanted, since they displace some of your code
        if supports("textDocument/inlayHint") then
          map("<leader>th", function()
            vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf }))
          end, "[T]oggle Inlay [H]ints")
        end

        -- Toggle semantic-token highlighting for this buffer, managed
        -- independently of the other integrations above.
        if supports("textDocument/semanticTokens/full") then
          map("<leader>ts", function()
            local enabled = vim.lsp.semantic_tokens.is_enabled({ bufnr = event.buf })
            vim.lsp.semantic_tokens.enable(not enabled, { bufnr = event.buf })
          end, "[T]oggle [S]emantic Tokens")
        end
      end,
    })

    -- Enable every catalog server. `vim.lsp.enable` only starts a server when a
    -- matching buffer is opened — no LSP process exists until it is needed.
    for _, name in ipairs(catalog.lsp_servers()) do
      vim.lsp.config(name, servers[name] or {})
      vim.lsp.enable(name)
    end
  end,
})

-- The mason toolchain is split into two independently initialized components.
--
-- Essential first-buffer component — the `mason` descriptor below:
--   * `mason.nvim` + `mason-lspconfig.nvim`.
--   * `mason.setup()` prepends mason's bin directory to `$PATH`.
--   * Two triggers, both required:
--       - `BufReadPre` — `nvim <file>` reads its first buffer *before*
--         VimEnter, and LSP clients spawn on FileType (also before VimEnter),
--         so without this trigger mason-installed servers
--         (lua-language-server, …) would not be executable when the first
--         buffer attaches.
--       - `VimEnter` — plain `nvim` sessions that read no file still get the
--         toolchain (and `$PATH`) for later `:e` / `:LspStart`.
--   * Already-installed servers are discovered and started by the eager `lsp`
--     descriptor via `vim.lsp.enable` — no registry sync is on that path.
--
-- Deferred maintenance component — the `mason-tools` descriptor further
-- below: mason-tool-installer, its install checks, and the `:Tools` command.
-- Nothing there is needed before the UI is up, so it activates on first use.
--
-- `:Mason` is stubbed in the meantime so the first invocation loads mason and
-- then replays.
plugins.register("mason", {
  spec = {
    "https://github.com/mason-org/mason.nvim",
    "https://github.com/mason-org/mason-lspconfig.nvim",
  },
  events = { "BufReadPre", "VimEnter" },
  cmds = {
    { name = "Mason" },
  },
  setup = function()
    -- Automatically install LSPs and related tools to stdpath for Neovim
    require("mason").setup({})

    -- Translates between nvim-lspconfig server names and mason.nvim package names
    -- (e.g. lua_ls <-> lua-language-server). `automatic_enable = false` keeps
    -- server startup under the catalog-driven `lsp` descriptor; this call only
    -- registers the name maps and `:LspInstall`/`:LspUninstall`.
    require("mason-lspconfig").setup({
      automatic_enable = false,
    })
  end,
})

-- Deferred maintenance component: mason-tool-installer and the catalog
-- `:Tools` command. Nothing here is needed before the UI is up, so it
-- activates on first use. `defer_register` keeps the spec off 'runtimepath'
-- entirely until then, which also keeps the plugin's own VimEnter install
-- check from ever registering at startup.
--
-- Its commands (`:Tools`, `:MasonTools*`) are stubbed meanwhile; the first
-- invocation loads the component and replays the command. `deps = { "mason" }`
-- guarantees `mason.setup()` (registry sources, `$PATH`) has run first, even
-- when activation precedes VimEnter (e.g. `nvim -c 'Tools status'`).
plugins.register("mason-tools", {
  spec = {
    "https://github.com/WhoIsSethDaniel/mason-tool-installer.nvim",
  },
  deps = { "mason" },
  defer_register = true,
  cmds = {
    { name = "Tools", nargs = "*", complete = tools_complete },
    { name = "MasonToolsUpdate" },
    { name = "MasonToolsUpdateSync" },
    { name = "MasonToolsInstall" },
    { name = "MasonToolsInstallSync" },
    { name = "MasonToolsClean" },
  },
  setup = function()
    require("mason-tool-installer").setup({
      ensure_installed = build_ensure_installed(),
      run_on_start = false,
    })

    vim.api.nvim_create_user_command("Tools", tools_command, {
      nargs = "*",
      desc = "Catalog tools: :Tools [status|install|update] [profile]",
      complete = tools_complete,
    })
  end,
})

-- Exposed for the headless smoke tests (see the phase plan).
return { ensure_installed = build_ensure_installed }

-- vim: ts=2 sts=2 sw=2 et
