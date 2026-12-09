-- Luacheck configuration
-- https://luacheck.readthedocs.io/en/stable/config.html

-- ============================================================
-- Runtime
-- ============================================================

std = "luajit"

-- ============================================================
-- Neovim API
-- ============================================================

-- Neovim globals and API namespaces.
read_globals = {
  "vim",
}

-- Mutable Neovim namespaces.
globals = {
  "vim.g",
  "vim.b",
  "vim.w",
  "vim.o",
  "vim.bo",
  "vim.wo",
  "vim.go",
  "vim.env",
  "vim.opt",
  "vim.opt_local",
  "vim.opt_global",
}

-- ============================================================
-- Plugin globals
-- ============================================================

files["lua/kickstart/plugins/snacks.lua"] = {
  read_globals = {
    "Snacks",
  },
}

-- ============================================================
-- Diagnostics
-- ============================================================

global = true
unused = true
redefined = true
unused_args = true
unused_secondaries = true
self = true

-- ============================================================
-- Strictness
-- ============================================================

allow_defined = false
allow_defined_top = false

-- ============================================================
-- Complexity
-- ============================================================

max_cyclomatic_complexity = 10

-- ============================================================
-- Line length
-- ============================================================

max_line_length = 120
max_code_line_length = 120
max_string_line_length = 120
max_comment_line_length = 120

-- ============================================================
-- Output
-- ============================================================

codes = true
ranges = true
color = true
