-- User extensions (plan §4 — extension contract).
--
-- Explicit requires — the old unordered `vim.fs.dir()` directory scan is
-- gone. Each module registers its descriptor(s) with `core.plugins` at
-- import (metadata only); activation is handled by `lua/plugins.lua`.
--
-- To add an extension: create `lua/custom/plugins/<name>.lua`, register a
-- descriptor there (see `lua/core/plugins.lua` for the shape), and require
-- it from the list below.

require("custom.plugins.better-escape")
