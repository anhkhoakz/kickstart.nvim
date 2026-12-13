-- [[ Benchmark timing marks ]] (performance plan — Phase 1 harness)
--
-- Loaded before init.lua with:
--   nvim --headless --cmd "lua dofile('scripts/bench/marks.lua')" [file]
--
-- Records wall-clock marks (ms since this file was loaded) for the events
-- that define first-buffer readiness, writes them to $NVIM_BENCH_OUT as
-- `name<TAB>ms` lines, and quits once readiness is reached:
--
--   no file:   VimEnter + the first vim.schedule callback
--   with file: first BufReadPost + the first vim.schedule callback +
--              first LspAttach (or $NVIM_BENCH_LSP_TIMEOUT ms after VimEnter
--              when no client attaches — the mark is then simply absent)
--
-- Quitting from a uv timer (via vim.schedule) keeps the measurement itself
-- out of every autocmd path being measured.

local uv = vim.uv
local t0 = uv.hrtime()

---@type table<string, number>
local marks = {}

---@param name string
local function mark(name)
  if marks[name] == nil then
    marks[name] = (uv.hrtime() - t0) / 1e6
  end
end

mark("load")

vim.api.nvim_create_autocmd(
  { "BufReadPre", "BufReadPost", "BufNewFile", "FileType", "VimEnter", "UIEnter", "LspAttach" },
  {
    callback = function(ev)
      mark(ev.event)
    end,
  }
)

-- The first scheduled callback marks when the event loop drained the work
-- deferred with vim.schedule() during startup.
vim.schedule(function()
  mark("sched")
end)

local has_file = vim.fn.argc() > 0
local lsp_timeout = tonumber(vim.env.NVIM_BENCH_LSP_TIMEOUT) or 2000
local hard_timeout = 15000

---@return number elapsed ms since load
local function elapsed()
  return (uv.hrtime() - t0) / 1e6
end

---@return boolean
local function ready()
  if marks.sched == nil or marks.VimEnter == nil then
    return false
  end
  if not has_file then
    return true
  end
  if marks.BufReadPost == nil and marks.BufNewFile == nil then
    return false
  end
  if marks.LspAttach ~= nil then
    return true
  end
  return marks.VimEnter + lsp_timeout < elapsed()
end

local function finish()
  mark("finish")
  -- An interactive session performs the first treesitter parse of the first
  -- buffer during its first redraw — but only when treesitter is actually
  -- attached to it (`ts_folds` is the treesitter module's buffer-local
  -- record; buffers reduced by the large-file guard have no highlighter,
  -- hence no parse to force). A headless session would defer that work to
  -- exit teardown, so force it here to keep wall time comparable to real
  -- first-buffer readiness (and to keep the quit path deterministic).
  local buf = vim.api.nvim_get_current_buf()
  if vim.b[buf].ts_folds then
    local ok, parser = pcall(vim.treesitter.get_parser, 0)
    if ok and parser then
      pcall(function()
        parser:parse()
      end)
    end
  end
  mark("ts_parse")
  local out = vim.env.NVIM_BENCH_OUT
  if out and out ~= "" then
    local f, err = io.open(out, "w")
    if f then
      local names = {}
      for name in pairs(marks) do
        names[#names + 1] = name
      end
      table.sort(names)
      for _, name in ipairs(names) do
        f:write(("%s\t%.2f\n"):format(name, marks[name]))
      end
      f:close()
    else
      io.stderr:write("marks.lua: cannot write " .. out .. ": " .. tostring(err) .. "\n")
    end
  end
  vim.cmd("qa!")
end

local timer = uv.new_timer()
timer:start(5, 5, function()
  if ready() or elapsed() > hard_timeout then
    mark("ready")
    timer:stop()
    timer:close()
    vim.schedule(finish)
  end
end)
