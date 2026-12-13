-- [[ core.largefile — centralized large-file policy ]]
--
-- One module owns the "is this buffer large?" decision, so every feature
-- that is expensive on huge buffers asks the same question instead of
-- measuring the buffer itself.
--
-- Detection runs on the read path, before expensive per-buffer work:
--
--   * `BufReadPre`  — a single `uv.fs_stat()` of the file name: a large
--     file is flagged before its contents are read (and before any
--     `BufReadPre`/`BufRead` handler registered later runs).
--   * `BufReadPost` — the authoritative verdict: file size plus the
--     buffer's line count (`nvim_buf_line_count` is O(1)).
--   * `BufWritePost` — the same verdict after a write, so a buffer that
--     *becomes* large while editing is covered too.
--
-- The verdict is buffer-local (`vim.b.largefile`, `vim.b.largefile_reduced`)
-- so switching buffers cannot leak it, and re-evaluating a buffer that
-- crosses a threshold either reduces or restores features through the
-- callbacks registered with `on_reduce()` / `on_restore()`. Both directions
-- are idempotent: reopening or reloading a buffer never re-runs work.
--
-- Thresholds are configured in exactly one place: `M.thresholds` below.

local M = {}

--- A buffer is large when EITHER threshold is exceeded: read cost scales
--- with bytes, per-line work (treesitter parsing, git diffs, linting) with
--- line count.
---
--- Sized from this workload rather than picked arbitrarily: the largest file
--- regularly edited by this config is ~19 KB / ~510 lines, ordinary sources
--- stay well under 100 KB / 10k lines, while generated or minified input
--- (the benchmark's large file: 2.2 MB / 62k lines) clears both by a wide
--- margin.
M.thresholds = {
  max_bytes = 512 * 1024, -- 512 KiB
  max_lines = 10000,
}

--- Features reduced while a buffer is large. This is also the content of
--- the buffer-local indicator (`vim.b.largefile_reduced`).
M.reduced_features = { "treesitter", "gitsigns", "lint" }

---@type fun(buf: integer)[]
local reducers = {}
---@type fun(buf: integer)[]
local restorers = {}

---Register a callback run when a buffer BECOMES large. Registered by
---feature modules from their own setup(); callbacks must be idempotent.
---@param fn fun(buf: integer)
function M.on_reduce(fn)
  reducers[#reducers + 1] = fn
end

---Register a callback run when a buffer is large NO LONGER (the file
---shrank below the thresholds and the buffer was re-read).
---@param fn fun(buf: integer)
function M.on_restore(fn)
  restorers[#restorers + 1] = fn
end

---@param buf integer
---@return boolean
function M.is_large(buf)
  return vim.b[buf].largefile == true
end

---@param buf integer
---@return string[]|nil features reduced in this buffer (nil when normal)
function M.reduced(buf)
  return vim.b[buf].largefile_reduced
end

---Move a buffer to a new verdict and run the matching callbacks on a real
---transition only — reopening/reloading without crossing a threshold is a
---no-op, so nothing can initialize twice.
---@param buf integer
---@param large boolean
local function verdict(buf, large)
  if (vim.b[buf].largefile == true) == large then
    return
  end

  if large then
    vim.b[buf].largefile = true
    vim.b[buf].largefile_reduced = M.reduced_features
  else
    vim.b[buf].largefile = nil
    vim.b[buf].largefile_reduced = nil
  end

  local callbacks = large and reducers or restorers
  for _, fn in ipairs(callbacks) do
    local ok, err = pcall(fn, buf)
    if not ok then
      vim.notify(
        ("Large-file %s callback failed:\n%s"):format(large and "reduce" or "restore", err),
        vim.log.levels.ERROR
      )
    end
  end
end

---Is the on-disk file at {path} over the byte threshold? One `stat()` —
---no content is read. Missing/special files are never "large" by size.
---@param path string|nil
---@return boolean
local function over_byte_threshold(path)
  if not path or path == "" then
    return false
  end
  local stat = vim.uv.fs_stat(path)
  return stat ~= nil and stat.size > M.thresholds.max_bytes
end

---The full verdict for a loaded buffer: on-disk size plus line count.
---@param buf integer
---@param path string|nil
local function evaluate(buf, path)
  local large = over_byte_threshold(path)
  if not large then
    large = vim.api.nvim_buf_line_count(buf) > M.thresholds.max_lines
  end
  verdict(buf, large)
end

---Register the detection autocmds. Called once, before any feature
---descriptor wires its own read-path handlers (so the verdict is already
---known when they run).
function M.setup()
  local group = vim.api.nvim_create_augroup("core-largefile", { clear = true })

  -- Before the read: flag by size only (line count is not meaningful yet).
  -- Reducers run here so features left over from a previous, smaller read
  -- of the same buffer are switched off before the new content arrives.
  vim.api.nvim_create_autocmd("BufReadPre", {
    group = group,
    callback = function(args)
      if over_byte_threshold(args.file) then
        verdict(args.buf, true)
      end
    end,
  })

  -- After the read: the authoritative verdict for this buffer.
  vim.api.nvim_create_autocmd("BufReadPost", {
    group = group,
    callback = function(args)
      evaluate(args.buf, args.file)
    end,
  })

  -- A buffer written for the first time (or grown past a threshold) is
  -- re-evaluated as well; `BufWritePost` runs on every save, and the check
  -- costs one `stat()` plus an O(1) line count.
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    callback = function(args)
      evaluate(args.buf, args.file)
    end,
  })
end

return M

-- vim: ts=2 sts=2 sw=2 et
