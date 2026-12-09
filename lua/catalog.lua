-- [[ Language catalog ]]
--
-- Single source of declarative metadata for the languages this configuration
-- supports: filetypes, LSP servers, formatters, linters, Treesitter parsers,
-- DAP adapters, and mason tool packages. The tool adapters (`lspconfig.lua`,
-- `conform.lua`, `lint.lua`, `treesitter.lua`, `debug.lua`) read this data;
-- they never declare language metadata themselves.
--
-- This module is API only: no data, no side effects on require. Profile data
-- lives in `lua/languages.lua`, plus the optional `lua/custom/languages.lua`
-- extension — both are loaded before any tooling module reads the catalog.
--
-- Registration is deterministic:
--   - a new `name` adds a profile (`filetypes` is required then);
--   - re-registering an existing `name` extends it: `filetypes` may be
--     omitted, list fields are unioned,
--     per-filetype tool tables merge key by key (declared keys replace,
--     undeclared keys keep their value), declared scalars override, and
--     omitted fields are preserved;
--   - filetypes, LSP servers, and DAP adapters belong to exactly one
--     profile — a conflicting claim from a different profile raises an
--     error, so ambiguous registrations are rejected instead of silently
--     coexisting.
--
-- Registration is idempotent: registering the same spec twice is a no-op.

local M = {}

--- Profile fields in declaration order; also the allow-list for validation.
local fields = { "name", "filetypes", "parsers", "lsp", "formatters", "linters", "mason", "dap", "format_on_save" }

--- Fields that are plain string lists: unioned when a profile is re-registered.
local array_fields = { "filetypes", "parsers", "lsp", "mason", "dap" }

--- Fields that are tables keyed by filetype: merged per key.
local tool_fields = { "formatters", "linters" }

---@class CatalogProfile
---@field name string
---@field filetypes? string[] filetypes owned by this profile (unique across profiles; required for new profiles)
---@field parsers? string[] Treesitter parsers (installed by `:InstallParsers`)
---@field lsp? string[] lspconfig server names (unique across profiles)
---@field formatters? table<string, string[]> conform formatters, keyed by filetype
---@field linters? table<string, string[]> nvim-lint linters, keyed by filetype
---@field mason? string[] mason packages for non-LSP tools
---@field dap? string[] mason-nvim-dap adapter packages (unique across profiles)
---@field format_on_save? boolean format buffers of these filetypes on save

---@type table<string, CatalogProfile>
local profiles = {}

---@type string[] profile names in registration order (stable query output)
local order = {}

---@type table<string, string> filetype -> owning profile
local filetype_owner = {}

---@type table<string, string> lspconfig server -> owning profile
local lsp_owner = {}

---@type table<string, string> DAP adapter package -> owning profile
local dap_owner = {}

---@param fmt string
---@param ... any
local function fail(fmt, ...)
  error(("catalog: " .. fmt):format(...), 2)
end

---@param value any
---@param field string
---@param profile string
local function check_string_list(value, field, profile)
  if type(value) ~= "table" then
    fail("profile '%s': '%s' must be a list of strings", profile, field)
  end
  for index, item in ipairs(value) do
    if type(item) ~= "string" or item == "" then
      fail("profile '%s': '%s[%d]' must be a non-empty string", profile, field, index)
    end
  end
end

---@param list string[]
---@param extra string[]
---@return string[] order-preserving union without duplicates
local function union(list, extra)
  local seen, out = {}, {}
  for _, item in ipairs(list) do
    if not seen[item] then
      seen[item] = true
      out[#out + 1] = item
    end
  end
  for _, item in ipairs(extra) do
    if not seen[item] then
      seen[item] = true
      out[#out + 1] = item
    end
  end
  return out
end

--- Validate that `profile` may claim every item (no mutation).
local function check_claims(profile, items, owners)
  for _, item in ipairs(items) do
    local owner = owners[item]
    if owner and owner ~= profile then
      fail("profile '%s': '%s' is already owned by profile '%s'", profile, item, owner)
    end
  end
end

--- Record ownership (call only after `check_claims` passed).
local function claim(profile, items, owners)
  for _, item in ipairs(items) do
    owners[item] = profile
  end
end

--- Every declared tool key must be a filetype the profile owns after the
--- registration being validated (no mutation).
local function check_tool_keys(profile, owned_filetypes, tool_tables)
  local owned = {}
  for _, filetype in ipairs(owned_filetypes) do
    owned[filetype] = true
  end
  for _, field in ipairs(tool_fields) do
    for filetype in pairs(tool_tables[field] or {}) do
      if not owned[filetype] then
        local owner = filetype_owner[filetype]
        if owner then
          fail("profile '%s': '%s' targets filetype '%s', owned by profile '%s'", profile, field, filetype, owner)
        end
        fail(
          "profile '%s': '%s' targets filetype '%s', which is not in this profile's 'filetypes'",
          profile,
          field,
          filetype
        )
      end
    end
  end
end

--- `filetypes` is required when creating a profile; when merging into an
--- existing one it may be omitted (the ownership claims stay unchanged).
--- List fields must be non-empty string lists.
local function validate_lists(name, spec, existing)
  if spec.filetypes == nil and not existing then
    fail("profile '%s': 'filetypes' must be a non-empty list of filetypes", name)
  end
  for _, field in ipairs(array_fields) do
    local value = spec[field]
    if value ~= nil then
      if type(value) ~= "table" or #value == 0 then
        fail("profile '%s': '%s' must be a non-empty list", name, field)
      end
      check_string_list(value, field, name)
    end
  end
end

--- Tool tables must map owned filetypes to non-empty string lists.
local function validate_tools(name, spec)
  for _, field in ipairs(tool_fields) do
    local tools = spec[field]
    if tools ~= nil then
      if type(tools) ~= "table" then
        fail("profile '%s': '%s' must be a table of filetype -> tool list", name, field)
      end
      for filetype, list in pairs(tools) do
        if type(filetype) ~= "string" then
          fail("profile '%s': '%s' keys must be filetypes", name, field)
        end
        check_string_list(list, field .. "['" .. filetype .. "']", name)
      end
    end
  end
end

--- Union declared list fields into the existing profile.
local function merge_list_fields(spec, existing)
  for _, field in ipairs(array_fields) do
    local value = spec[field]
    if value then
      existing[field] = union(existing[field] or {}, value)
    end
  end
end

--- Merge declared tool tables key by key: declared keys replace.
local function merge_tool_fields(spec, existing)
  for _, field in ipairs(tool_fields) do
    local tools = spec[field]
    if tools then
      local target = existing[field] or {}
      for filetype, list in pairs(tools) do
        target[filetype] = vim.deepcopy(list)
      end
      existing[field] = target
    end
  end
end

--- Validate a registration spec (no mutation).
---@param name string
---@param spec CatalogProfile
---@param existing CatalogProfile|nil profile currently registered under `name`, if any
---@return string[] filetypes this profile owns after the registration
local function validate(name, spec, existing)
  for key in pairs(spec) do
    if not vim.tbl_contains(fields, key) then
      fail("profile '%s': unknown field '%s' (allowed: %s)", name, key, table.concat(fields, ", "))
    end
  end
  if spec.format_on_save ~= nil and type(spec.format_on_save) ~= "boolean" then
    fail("profile '%s': 'format_on_save' must be a boolean", name)
  end
  validate_lists(name, spec, existing)
  validate_tools(name, spec)
  local owned = spec.filetypes or {}
  if existing then
    owned = union(existing.filetypes, owned)
  end
  return owned
end

--- Create a new profile (call only after `validate` and `check_claims`).
local function create_profile(name, spec)
  local profile = vim.deepcopy(spec)
  claim(name, profile.filetypes, filetype_owner)
  claim(name, profile.lsp or {}, lsp_owner)
  claim(name, profile.dap or {}, dap_owner)
  profiles[name] = profile
  order[#order + 1] = name
  return profile
end

--- Merge `spec` into an existing profile: lists union, declared tool lists
--- replace, declared scalars override, omitted fields are preserved.
local function extend_profile(name, spec, existing)
  merge_list_fields(spec, existing)
  claim(name, existing.filetypes, filetype_owner)
  claim(name, existing.lsp or {}, lsp_owner)
  claim(name, existing.dap or {}, dap_owner)
  merge_tool_fields(spec, existing)
  if spec.format_on_save ~= nil then
    existing.format_on_save = spec.format_on_save
  end
  return existing
end

--- Register (or extend) a language profile.
---@param spec CatalogProfile profile metadata; see the class fields above
---@return CatalogProfile the registered, merged profile
function M.register(spec)
  if type(spec) ~= "table" then
    fail("registration must be a table, got %s", type(spec))
  end
  local name = spec.name
  if type(name) ~= "string" or name == "" then
    fail("field 'name' must be a non-empty string")
  end

  -- Validate the full resulting state BEFORE mutating anything, so a failed
  -- registration leaves the catalog untouched.
  local existing = profiles[name]
  local owned_filetypes = validate(name, spec, existing)
  check_claims(name, spec.filetypes or {}, filetype_owner)
  if spec.lsp then
    check_claims(name, spec.lsp, lsp_owner)
  end
  if spec.dap then
    check_claims(name, spec.dap, dap_owner)
  end
  check_tool_keys(name, owned_filetypes, spec)

  if not existing then
    return create_profile(name, spec)
  end
  return extend_profile(name, spec, existing)
end

--- Registered profiles in registration order (read-only).
---@return CatalogProfile[]
function M.list()
  local out = {}
  for index, name in ipairs(order) do
    out[index] = profiles[name]
  end
  return out
end

---@param name string
---@return CatalogProfile|nil
function M.get(name)
  return profiles[name]
end

--- filetype -> conform formatter list.
---@return table<string, string[]>
function M.formatters_by_ft()
  local out = {}
  for _, name in ipairs(order) do
    for filetype, list in pairs(profiles[name].formatters or {}) do
      out[filetype] = vim.deepcopy(list)
    end
  end
  return out
end

--- filetype -> nvim-lint linter list.
---@return table<string, string[]>
function M.linters_by_ft()
  local out = {}
  for _, name in ipairs(order) do
    for filetype, list in pairs(profiles[name].linters or {}) do
      out[filetype] = vim.deepcopy(list)
    end
  end
  return out
end

--- Ordered union of all declared Treesitter parsers.
---@return string[]
function M.parsers()
  local out = {}
  for _, name in ipairs(order) do
    out = union(out, profiles[name].parsers or {})
  end
  return out
end

--- Ordered union of all declared lspconfig server names.
---@return string[]
function M.lsp_servers()
  local out = {}
  for _, name in ipairs(order) do
    out = union(out, profiles[name].lsp or {})
  end
  return out
end

--- Ordered union of all declared mason packages (non-LSP tools).
---@return string[]
function M.mason_packages()
  local out = {}
  for _, name in ipairs(order) do
    out = union(out, profiles[name].mason or {})
  end
  return out
end

--- Ordered union of all declared DAP adapter packages.
---@return string[]
function M.dap_adapters()
  local out = {}
  for _, name in ipairs(order) do
    out = union(out, profiles[name].dap or {})
  end
  return out
end

--- Set of filetypes whose profile opts into format-on-save.
---@return table<string, boolean>
function M.format_filetypes()
  local out = {}
  for _, name in ipairs(order) do
    local profile = profiles[name]
    if profile.format_on_save then
      for _, filetype in ipairs(profile.filetypes) do
        out[filetype] = true
      end
    end
  end
  return out
end

return M
