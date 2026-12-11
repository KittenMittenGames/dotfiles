# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

Personal dotfiles shared between two machines: a work Mac (Apple Silicon, Homebrew) and a home Linux box (omarchy/Arch, pacman + yay). The repo layout mirrors `$HOME`; `setup.sh` symlinks tracked configs into place and installs packages so either machine is "good to go" with one command.

Read `CONTEXT.md` first — it defines the project's vocabulary (adopted config, required command, package list, doctor, converge, OS seam) and must be used consistently. Decisions are recorded as ADRs in `docs/adr/` (repo-level) and `.config/nvim/docs/adr/` (nvim-specific).

## Commands

```sh
./setup.sh          # converge: install packages, link adopted configs, fix machine state, then run doctor
./setup.sh doctor   # read-only health check; exits non-zero if the machine is not good to go
```

There is no build, lint, or test suite. After changing `setup.sh`, run `./setup.sh doctor` to verify — doctor never mutates the machine, so it is always safe. Any check that *changes* state belongs in converge, never in doctor.

`setup.sh` must stay bash-3.2 compatible (macOS ships bash 3.2) — no associative arrays, no `${var,,}`, etc.

## Architecture

The central contract lives in `setup.sh`:

- **`LINKS`** — the adopted configs. Each entry is a path relative to both the repo and `$HOME`; converge symlinks `$DOTFILES/<path>` → `$HOME/<path>` per-directory (never `~/.config` wholesale — omarchy owns parts of `~/.config` on Linux; see ADR 0001). Adding a new config means adding the files under the mirrored path *and* adding the path to `LINKS`.
- **`REQUIRED_COMMANDS`** — the single cross-machine contract for "good to go". A new tool goes here first, then gets satisfied in *both* package lists: `Brewfile` (macOS) and `packages.arch`/`packages.aur` (Arch). Doctor checks the contract, not the package lists.

### OS differences

Kept deliberately tiny, handled two ways:

- **Runtime branching** in fish (`test (uname) = Darwin`) — preferred when the config language supports it.
- **The OS seam** for configs that can't branch: ghostty's shared config includes `config-file = ?os.conf`, and converge writes a machine-local, gitignored `~/.config/ghostty/os.conf`. Mac-only or Linux-only settings must never sit in a shared config file.

Machine-local state (`fish_variables`, ghostty `os.conf`, nvim `.netcoredbg_hist`) is gitignored and never tracked.

### Neovim config

`.config/nvim` uses Neovim's native `vim.pack` as the *only* plugin manager (no lazy.nvim — see its ADR). Each lua module installs its own plugins with `vim.pack.add` and calls `setup()` directly; plugin specs in lazy.nvim format (`dependencies`, `event`, `opts`) must not be reintroduced.
