# 0001 — Manage plugins with native vim.pack instead of lazy.nvim

Date: 2026-07-01
Status: Accepted

## Context

This config started from kickstart.nvim, which uses lazy.nvim. Over time parts
were migrated to Neovim 0.12's native `vim.pack` (mason in `lsp.lua`, gruvbox in
`appearance.lua`), leaving two package managers active at once. That caused
mason.nvim to be installed twice (once by each manager) and made plugin errors
hard to attribute.

## Decision

`vim.pack` is the only plugin manager. Every module installs its own plugins
with `vim.pack.add` and calls `setup()` directly. lazy.nvim, its lockfile, and
its spec format (`dependencies`, `event`, `keys`, `opts`) are gone.

Consequences of the trade-off we accepted:

- **No lazy-loading.** Everything loads at startup. If startup time becomes a
  problem, the fix is deleting plugins, not re-adding a manager.
- **Build steps are manual.** A `PackChanged` autocmd in `lua/plugins.lua` runs
  `make` for telescope-fzf-native and LuaSnip. New plugins with build steps need
  a case there.
- **Branch pins are explicit.** Repos whose default branch moved to an
  incompatible rewrite are pinned: harpoon (`master` = v1 API), telescope
  (`0.1.x`). nvim-treesitter is pinned to `main` (the rewrite) because the
  frozen `master` branch crashes on nvim 0.12.3; parsers are installed via
  `require('nvim-treesitter').install()` and highlighting starts per-buffer
  from a FileType autocmd.
- **Updates** happen via `vim.pack.update()`; the lockfile is
  `nvim-pack-lock.json`.

## Alternatives considered

- **lazy.nvim owns everything**: smallest diff and keeps lazy-loading, but the
  config had already started moving native (native `vim.lsp.config`/`enable`,
  `vim.pack` in two files), and staying on lazy meant carrying its abstraction
  for no feature we still used.
- **Keep both, dedupe mason**: cheapest, but preserves the ambiguity that
  caused the duplicate-install problem.
