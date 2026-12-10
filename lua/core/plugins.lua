-- [[ core.plugins — minimal plugin registry around `vim.pack` ]]
--
-- Separates plugin *specifications* (where a plugin comes from) from plugin
-- *configuration* (when and how it activates). Descriptor modules register
-- metadata at import — no plugin `require`s, keymaps, or autocmds — and
-- `lua/plugins.lua` drives the lifecycle:
--
--   1. `flush()` — one `vim.pack.add(specs, { load = false })` for every
--      registered spec (installs missing plugins, puts them on 'runtimepath';
--      plugin/ files are sourced later by Neovim's normal load phase).
--   2. `wire()`  — activates descriptors with no triggers (eager) in
--      registration order, and registers triggers for the rest.
--
-- Descriptor shape (only `spec` is required):
--   {
--     spec = { ... },             -- vim.pack specifications
--     setup = function() end,     -- configuration, run once on activation
--     deps = { "name" },          -- descriptors activated first (topological)
--     events = { "BufReadPre" },  -- autocmd events that activate
--     filetypes = { "lua" },      -- FileType patterns that activate
--     keys = { { "n", "<F5>" } }, -- temporary keymaps that activate, then replay
--     cmds = { "Mason" },         -- temporary user commands that activate, then replay
--     defer_register = true,      -- specs are added only on first activation
--                                 --   (keeps a plugin off 'runtimepath' entirely)
--   }
--
-- Guarantees: registration once per name, activation once per name (idempotent),
-- dependencies before dependents, cycle detection, setup failures reported via
-- `vim.notify` without breaking startup.

local M = {}

---@type table<string, table>
local descriptors = {}
---@type string[]
local order = {}
---@type table<string, boolean>
local activated = {}
---@type table<string, boolean>
local activating = {}
---@type table<string, boolean> -- whose specs are already in vim.pack
local registered = {}
---@type table<string, string[]> -- user commands created as activation stubs
local cmd_stubs = {}
---@type table<string, string[]> -- buffer-safe key placeholders ("mode\0lhs")
local key_stubs = {}
local flushed = false

local KNOWN_FIELDS = {
  spec = true,
  setup = true,
  deps = true,
  events = true,
  filetypes = true,
  keys = true,
  cmds = true,
  defer_register = true,
}

local function fail(msg)
  error("[core.plugins] " .. msg, 0)
end

---Validate a descriptor's identity and required `spec`.
---@param name string
---@param desc table
local function validate_shape(name, desc)
  if type(name) ~= "string" or name == "" then
    fail("descriptor name must be a non-empty string")
  end
  if descriptors[name] then
    fail(("descriptor '%s' is already registered"):format(name))
  end
  if type(desc) ~= "table" then
    fail(("descriptor '%s' must be a table"):format(name))
  end
  if type(desc.spec) ~= "table" then
    fail(("descriptor '%s' needs a 'spec' table"):format(name))
  end
end

---Validate the descriptor's fields and trigger/setup consistency.
---@param name string
---@param desc table
local function validate_fields(name, desc)
  for field in pairs(desc) do
    if not KNOWN_FIELDS[field] then
      fail(("descriptor '%s' has unknown field '%s'"):format(name, field))
    end
  end
  local has_trigger = desc.events or desc.filetypes or desc.keys or desc.cmds
  if has_trigger and desc.setup == nil then
    fail(("descriptor '%s' declares triggers but no setup function"):format(name))
  end
end

---Validate a descriptor and register it. Metadata only — no side effects.
---@param name string unique descriptor name
---@param desc table descriptor (see module header)
function M.register(name, desc)
  validate_shape(name, desc)
  validate_fields(name, desc)
  descriptors[name] = desc
  order[#order + 1] = name

  -- Registrations after the flush (runtime extensions, tests) are added
  -- immediately so activation keeps its "specs are on rtp" contract.
  if flushed and not desc.defer_register and #desc.spec > 0 then
    vim.pack.add(desc.spec, { load = false })
    registered[name] = true
  end
end

---Add every registered (non-deferred) spec to the session exactly once.
function M.flush()
  if flushed then
    return
  end
  flushed = true
  local specs = {}
  for _, name in ipairs(order) do
    local desc = descriptors[name]
    if not desc.defer_register and #desc.spec > 0 and not registered[name] then
      registered[name] = true
      for _, spec in ipairs(desc.spec) do
        specs[#specs + 1] = spec
      end
    end
  end
  if #specs > 0 then
    vim.pack.add(specs, { load = false })
  end
end

---Delete activation stubs created for a descriptor (its real keymaps and
---commands, registered by setup, take their place).
---@param name string
local function clear_stubs(name)
  for _, lhs in ipairs(cmd_stubs[name] or {}) do
    pcall(vim.api.nvim_del_user_command, lhs)
  end
  cmd_stubs[name] = nil
  for _, map in ipairs(key_stubs[name] or {}) do
    local mode, key = map:match("^(.-)\0(.*)$")
    pcall(vim.keymap.del, mode, key)
  end
  key_stubs[name] = nil
end

---Run a descriptor's setup exactly once, dependencies first.
---@param name string
function M.activate(name)
  local desc = descriptors[name]
  if not desc then
    fail(("descriptor '%s' is not registered"):format(name))
  end
  if activating[name] then
    fail(("dependency cycle involving '%s'"):format(name))
  end
  if activated[name] then
    return
  end
  activated[name] = true
  activating[name] = true

  for _, dep in ipairs(desc.deps or {}) do
    M.activate(dep)
  end

  -- Deferred registrations join vim.pack on first activation (post-init, so
  -- plugin/ files are sourced by this very add).
  if desc.defer_register and not registered[name] then
    registered[name] = true
    vim.pack.add(desc.spec)
  end

  clear_stubs(name)

  if desc.setup then
    local ok, err = xpcall(desc.setup, debug.traceback)
    if not ok then
      activated[name] = false
      activating[name] = nil
      vim.notify(("Plugin setup for '%s' failed:\n%s"):format(name, err), vim.log.levels.ERROR)
    end
  end
  activating[name] = nil
end

---Activation triggers -----------------------------------------------------------------

---@param name string
---@param event string
local function wire_event(name, event)
  vim.api.nvim_create_autocmd(event, {
    group = "core-plugins",
    callback = function()
      M.activate(name)
    end,
  })
end

---@param name string
---@param filetypes string[]
local function wire_filetypes(name, filetypes)
  vim.api.nvim_create_autocmd("FileType", {
    group = "core-plugins",
    pattern = filetypes,
    callback = function()
      M.activate(name)
    end,
  })
end

---Key placeholders: remove themselves, activate, then replay the key so the
---real mapping (registered by setup) handles it.
---@param name string
---@param key string[] { mode, lhs }
local function wire_key(name, key)
  local mode, lhs = key[1], key[2]
  -- vim.keycode() does not expand <leader>/<localleader>; resolve them now so
  -- the replayed keystrokes hit the real mapping setup registers.
  local resolved = lhs:gsub("<[lL]ocal[lL]eader>", vim.g.maplocalleader or "\\")
  resolved = resolved:gsub("<leader>", vim.g.mapleader or "\\")
  key_stubs[name] = key_stubs[name] or {}
  key_stubs[name][#key_stubs[name] + 1] = mode .. "\0" .. lhs
  vim.keymap.set(mode, lhs, function()
    clear_stubs(name)
    M.activate(name)
    vim.api.nvim_feedkeys(vim.keycode(resolved), "m", false)
  end, { desc = ("Load %s"):format(name), nowait = true })
end

---Command placeholders: delete themselves, activate, then re-issue the command
---so setup's real definition (if any) handles it.
---@param name string
---@param cmd string|table string or { name, nargs, complete }
local function wire_cmd(name, cmd)
  local opts = type(cmd) == "table" and cmd or { name = cmd }
  if vim.fn.exists(":" .. opts.name) == 2 then
    return -- already defined (e.g. by a plugin/ file); nothing to stub
  end
  cmd_stubs[name] = cmd_stubs[name] or {}
  cmd_stubs[name][#cmd_stubs[name] + 1] = opts.name
  vim.api.nvim_create_user_command(opts.name, function(cmd_opts)
    clear_stubs(name)
    M.activate(name)
    local ok, err = pcall(vim.api.nvim_cmd, { cmd = opts.name, args = cmd_opts.fargs }, {})
    if not ok then
      vim.notify(("'%s' is not available: %s"):format(opts.name, err), vim.log.levels.ERROR)
    end
  end, {
    nargs = opts.nargs or "*",
    complete = opts.complete,
    desc = ("Load %s"):format(name),
  })
end

---Has this descriptor any activation trigger?
---@param desc table
---@return boolean
local function is_deferred(desc)
  return desc.events ~= nil or desc.filetypes ~= nil or desc.keys ~= nil or desc.cmds ~= nil
end

---Register triggers for one deferred descriptor.
---@param name string
local function wire_triggers(name)
  local desc = descriptors[name]
  for _, event in ipairs(desc.events or {}) do
    wire_event(name, event)
  end
  if desc.filetypes then
    wire_filetypes(name, desc.filetypes)
  end
  for _, key in ipairs(desc.keys or {}) do
    wire_key(name, key)
  end
  for _, cmd in ipairs(desc.cmds or {}) do
    wire_cmd(name, cmd)
  end
end

---Flush specs, then activate eager descriptors in registration order and wire
---triggers for deferred ones. Call once, after all descriptors are registered.
function M.wire()
  M.flush()
  vim.api.nvim_create_augroup("core-plugins", { clear = false })
  for _, name in ipairs(order) do
    if is_deferred(descriptors[name]) then
      wire_triggers(name)
    else
      M.activate(name)
    end
  end
end

---Is a descriptor already activated? (introspection for tests/health)
---@param name string
---@return boolean
function M.is_activated(name)
  return activated[name] == true
end

return M
