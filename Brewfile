# macOS packages — exists to satisfy the required-commands contract in setup.sh.
# Linux equivalent: packages.arch / packages.aur.

brew "fish"
brew "neovim"
brew "tmux"
brew "git"
brew "gh"
brew "fzf"
brew "zoxide"
brew "atuin"
brew "starship"
brew "eza"
brew "glow"
brew "fd"
brew "bat"
brew "lazygit"
brew "yazi"
brew "btop"
brew "sesh"
# java: JVM for the sonarlint language server (Mason installs the jar, not a runtime)
brew "openjdk"

# Mac-only machine state, not a required command: sets NvimOpen.app as the
# default opener for text-ish files (see ADR 0002).
brew "duti"

# Backs the gdformat required-command: gdtoolkit is pip-only, so install_gdtoolkit
# in setup.sh runs `pipx install gdtoolkit` (no Homebrew formula exists).
brew "pipx"

cask "ghostty"
cask "font-jetbrains-mono-nerd-font"

# The Godot engine itself. Not a required command (GUI app, no CLI on PATH).
# Provides the debug adapter (:6006) used by custom/plugins/godot.lua and the
# in-editor LSP (:6005) that lsp/gdscript.lua falls back to when gdls is absent.
# gdls (the gdls required-command) has no formula: install_gdls in setup.sh
# builds it with cargo.
cask "godot"
