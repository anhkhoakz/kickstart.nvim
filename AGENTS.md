# Repository Guidelines

## Project Structure & Module Organization

This is a modular Neovim configuration derived from Kickstart. `init.lua` is the entrypoint; it loads `lua/options.lua`, `lua/keymaps.lua`, `lua/pack.lua`, and `lua/plugins.lua` in that order. Keep shared configuration in those focused modules.

Plugin configuration lives in `lua/kickstart/plugins/`, one Lua module per plugin or feature (for example, `lspconfig.lua` and `lint.lua`). Put local, user-specific extensions in `lua/custom/plugins/`; its loader imports every `*.lua` file except `init.lua`, so do not depend on implicit load order. Keep dependent setup in the same module or require modules explicitly. `plans/` contains design and migration notes; update it only when the implementation plan changes.

## Development & Verification

Start Neovim normally with `nvim`; `vim.pack` installs declared plugins on first use.

- `nvim --headless -c 'quit'` verifies that the configuration starts without opening the UI.
- `nvim --headless '+checkhealth' '+qa'` runs Neovim and plugin health checks; address warnings relevant to changed features.
- `nvim -l lua/kickstart/health.lua` is not a substitute for startup testing: modules expect the Neovim runtime. Prefer the headless commands above.
- Within Neovim, run `:lua vim.pack.update(nil, { offline = true })` to inspect plugin state and `:lua vim.pack.update()` to update plugins.

The configuration expects tools such as `git`, `make`, `unzip`, and `rg`; feature-specific tools include `rumdl` for Markdown linting.

## Style & Naming

Write Lua formatted by StyLua (`.stylua.toml`): two spaces, Unix line endings, a 160-column maximum, and single quotes where StyLua can choose. Run `stylua .` before submitting changes. Name modules in lowercase snake case and match the Lua require path, such as `lua/kickstart/plugins/todo-comments.lua` → `require 'kickstart.plugins.todo-comments'`. Preserve the configuration’s compact guard clauses and existing comment style.

## Testing Guidelines

There is no standalone test suite. For each change, run the headless startup check and exercise the affected command, mapping, or filetype in Neovim. For plugin changes, confirm a clean first load and, where applicable, run `:checkhealth`.

## Commits & Pull Requests

Use concise Conventional Commit-style subjects, e.g. `refactor(nvim): migrate UI workspace to snacks.nvim` or `fix(lint): configure rumdl`. Keep commits scoped. Pull requests should explain the user-visible behavior, list validation performed, link related issues or plans, and include screenshots or short recordings for UI or mapping changes.
