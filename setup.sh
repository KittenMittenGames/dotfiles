#!/usr/bin/env bash
#
# One command to make this machine good to go.
#
#   ./setup.sh          converge: install packages, link adopted configs,
#                       clone tpm, fix login shell — then run doctor
#   ./setup.sh doctor   check everything, change nothing; exit 1 if unhealthy
#
# Works on macOS (Homebrew) and Arch/omarchy (pacman + yay).
# Must stay bash-3.2 compatible (macOS ships bash 3.2).

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OS="$(uname -s)" # Darwin | Linux

case "$OS" in
Darwin) FISH_PATH=/opt/homebrew/bin/fish ;;
Linux) FISH_PATH=/usr/bin/fish ;;
*)
  echo "unsupported OS: $OS" >&2
  exit 1
  ;;
esac

# Adopted configs. Repo layout mirrors $HOME, so each path is both the
# source (under $DOTFILES) and the target (under $HOME).
LINKS=(
  .config/atuin
  .config/bat
  .config/btop
  .config/fish
  .config/ghostty
  .config/git
  .config/glow
  .config/lazygit
  .config/nvim
  .config/rubocop
  .config/starship.toml
  .config/tmux-neovim.sh
  .config/tmuxinator
  .config/yazi
  .local/share/tmux-sessionizer
  .tmux.conf
)

# The contract: every one of these must resolve on PATH on every machine.
# Package lists (Brewfile / packages.arch) exist to satisfy this list.
REQUIRED_COMMANDS=(
  fish nvim tmux ghostty git gh
  fzf zoxide atuin starship eza glow fd bat
  lazygit yazi btop sesh
  gdformat gdls
  java
)

TPM_DIR="$HOME/.tmux/plugins/tpm"
OS_CONF="$HOME/.config/ghostty/os.conf"

# nvim as the default opener (macOS only — see ADR 0002). Converge compiles
# nvim-open.applescript into a droplet app and points these extensions at it
# with duti. duti is mac-only machine state, not a required command.
NVIM_OPEN_SRC="$DOTFILES/nvim-open.applescript"
NVIM_OPEN_APP="$HOME/Applications/NvimOpen.app"
NVIM_OPEN_ID="com.jojooatey.nvim-open"
NVIM_OPEN_EXTENSIONS=(md txt json yaml yml toml lua sh fish csv log conf ini xml)
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# ---------- output helpers ----------

if [ -t 1 ]; then
  GREEN=$'\033[32m' YELLOW=$'\033[33m' RED=$'\033[31m' BOLD=$'\033[1m' RESET=$'\033[0m'
else
  GREEN='' YELLOW='' RED='' BOLD='' RESET=''
fi

OK_COUNT=0 WARN_COUNT=0 FAIL_COUNT=0
ok() { OK_COUNT=$((OK_COUNT + 1)); echo "  ${GREEN}ok${RESET}    $*"; }
warn() { WARN_COUNT=$((WARN_COUNT + 1)); echo "  ${YELLOW}warn${RESET}  $*"; }
fail() { FAIL_COUNT=$((FAIL_COUNT + 1)); echo "  ${RED}FAIL${RESET}  $*"; }
section() { echo; echo "${BOLD}$*${RESET}"; }

# ---------- converge steps ----------

install_packages() {
  section "packages"
  if [ "$OS" = Darwin ]; then
    if ! command -v brew >/dev/null; then
      fail "homebrew missing — install it first: https://brew.sh"
      return 1
    fi
    brew bundle --file="$DOTFILES/Brewfile"
  else
    sed 's/#.*//' "$DOTFILES/packages.arch" | xargs sudo pacman -S --needed --noconfirm
    if [ -s "$DOTFILES/packages.aur" ]; then
      if command -v yay >/dev/null; then
        sed 's/#.*//' "$DOTFILES/packages.aur" | xargs yay -S --needed --noconfirm
      else
        warn "yay not found — install AUR packages manually: $(cat "$DOTFILES/packages.aur")"
      fi
    fi
  fi
}

# gdformat/gdlint come from the pip-only gdtoolkit — no Homebrew formula, so on
# mac we install it into a pipx venv (pipx is in the Brewfile; ~/.local/bin is
# already on PATH via config.fish). Arch gets it from packages.aur instead.
install_gdtoolkit() {
  [ "$OS" = Darwin ] || return 0
  section "gdtoolkit (gdformat/gdlint)"
  if command -v gdformat >/dev/null; then
    ok "gdformat present"
    return
  fi
  if ! command -v pipx >/dev/null; then
    fail "pipx missing — brew bundle should have installed it"
    return
  fi
  pipx install gdtoolkit
  ok "gdtoolkit installed via pipx"
}

# gdls (standalone GDScript LSP) has no brew/pacman/AUR package — it is built
# from its git repo with cargo on both machines. Rust itself is not managed here:
# rustup (https://rustup.rs) is expected, and stable is refreshed first because
# gdls tracks a recent rust-version.
install_gdls() {
  section "gdls (GDScript language server)"
  if command -v gdls >/dev/null; then
    ok "gdls present"
    return
  fi
  if ! command -v cargo >/dev/null; then
    fail "cargo missing — install rustup first: https://rustup.rs"
    return
  fi
  if command -v rustup >/dev/null; then
    rustup update stable
  fi
  if cargo install --locked --git https://github.com/kurushimee/gdls gd_server; then
    ok "gdls installed via cargo into ~/.cargo/bin"
  else
    fail "cargo install of gdls failed"
  fi
}

# Back-up-then-link policy: a correct symlink is left alone, a wrong symlink
# is replaced (it's only a pointer), a real file/dir is moved once to
# <name>.pre-dotfiles — an existing backup is never overwritten.
link_one() {
  local rel="$1" src target
  src="$DOTFILES/$rel"
  target="$HOME/$rel"

  if [ ! -e "$src" ]; then
    fail "$rel missing from repo"
    return
  fi

  if [ -L "$target" ]; then
    if [ "$(readlink "$target")" = "$src" ]; then
      ok "$rel"
      return
    fi
    rm "$target"
  elif [ -e "$target" ]; then
    if [ -e "$target.pre-dotfiles" ]; then
      fail "$rel: both a real file and a .pre-dotfiles backup exist — resolve manually"
      return
    fi
    mv "$target" "$target.pre-dotfiles"
    warn "$rel: existing file moved to $rel.pre-dotfiles"
  fi

  mkdir -p "$(dirname "$target")"
  ln -s "$src" "$target"
  ok "$rel linked"
}

make_links() {
  section "links"
  if [ -L "$HOME/.config" ]; then
    fail "~/.config is itself a symlink (old wholesale setup) — migrate before linking"
    return 1
  fi
  local rel
  for rel in "${LINKS[@]}"; do
    link_one "$rel"
  done
}

# Machine-local ghostty overrides (gitignored; included by the shared config
# via `config-file = ?os.conf`). Created once, then owned by the machine.
write_os_conf() {
  section "ghostty os.conf"
  if [ -f "$OS_CONF" ]; then
    ok "os.conf present"
    return
  fi
  {
    echo "# Machine-local ghostty overrides ($OS). Gitignored — edit freely."
    echo "# Redundant once fish is the login shell, but harmless either way."
    echo "command = $FISH_PATH"
  } >"$OS_CONF"
  ok "os.conf created for $OS"
}

install_tpm() {
  section "tmux plugin manager"
  if [ -d "$TPM_DIR" ]; then
    ok "tpm present"
  else
    git clone --depth 1 https://github.com/tmux-plugins/tpm "$TPM_DIR"
    ok "tpm cloned — run prefix+I inside tmux to install plugins"
  fi
}

# Build the NvimOpen droplet and make it the default opener for text-ish
# extensions. Rebuilds only when the applescript source is newer than the
# compiled app; duti calls are idempotent.
setup_nvim_open() {
  [ "$OS" = Darwin ] || return 0
  section "nvim as default opener"
  if ! command -v duti >/dev/null; then
    fail "duti missing — brew bundle should have installed it"
    return
  fi
  local compiled="$NVIM_OPEN_APP/Contents/Resources/Scripts/main.scpt"
  if [ ! -e "$compiled" ] || [ "$NVIM_OPEN_SRC" -nt "$compiled" ]; then
    rm -rf "$NVIM_OPEN_APP"
    mkdir -p "$HOME/Applications"
    osacompile -o "$NVIM_OPEN_APP" "$NVIM_OPEN_SRC"
    # osacompile doesn't set a bundle id; duti needs a stable one. The droplet
    # claims every extension ("*") but only as Viewer — promote to Editor.
    /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string $NVIM_OPEN_ID" "$NVIM_OPEN_APP/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleDocumentTypes:0:CFBundleTypeRole Editor" "$NVIM_OPEN_APP/Contents/Info.plist"
    codesign -f -s - "$NVIM_OPEN_APP" 2>/dev/null
    "$LSREGISTER" -f "$NVIM_OPEN_APP"
    ok "NvimOpen.app built"
  else
    ok "NvimOpen.app up to date"
  fi
  local ext
  for ext in "${NVIM_OPEN_EXTENSIONS[@]}"; do
    duti -s "$NVIM_OPEN_ID" ".$ext" all
  done
  ok "default opener set for: ${NVIM_OPEN_EXTENSIONS[*]}"
}

current_login_shell() {
  if [ "$OS" = Darwin ]; then
    dscl . -read "/Users/$USER" UserShell 2>/dev/null | awk '{print $2}'
  else
    getent passwd "$USER" | cut -d: -f7
  fi
}

set_login_shell() {
  section "login shell"
  if [ "$(current_login_shell)" = "$FISH_PATH" ]; then
    ok "login shell is fish"
    return
  fi
  if [ ! -t 0 ]; then
    warn "login shell is not fish; run interactively:"
    warn "  grep -qx '$FISH_PATH' /etc/shells || echo '$FISH_PATH' | sudo tee -a /etc/shells"
    warn "  chsh -s '$FISH_PATH'"
    return
  fi
  grep -qx "$FISH_PATH" /etc/shells || echo "$FISH_PATH" | sudo tee -a /etc/shells >/dev/null
  chsh -s "$FISH_PATH"
  ok "login shell changed to fish (takes effect on next login)"
}

# ---------- doctor checks (read-only) ----------

check_links() {
  section "links"
  if [ -L "$HOME/.config" ]; then
    fail "~/.config is a wholesale symlink — run the migration / converge"
    return
  fi
  local rel src target
  for rel in "${LINKS[@]}"; do
    src="$DOTFILES/$rel"
    target="$HOME/$rel"
    if [ -L "$target" ] && [ "$(readlink "$target")" = "$src" ]; then
      ok "$rel"
    elif [ -L "$target" ]; then
      fail "$rel: links to $(readlink "$target"), expected $src"
    elif [ -e "$target" ]; then
      fail "$rel: exists but is not a symlink"
    else
      fail "$rel: missing"
    fi
    if [ -e "$target.pre-dotfiles" ]; then
      warn "$rel.pre-dotfiles backup still around — compare & delete when ready"
    fi
  done
}

check_commands() {
  section "required commands"
  local cmd missing=0
  for cmd in "${REQUIRED_COMMANDS[@]}"; do
    if command -v "$cmd" >/dev/null; then
      OK_COUNT=$((OK_COUNT + 1))
    else
      fail "$cmd not on PATH"
      missing=1
    fi
  done
  if [ "$missing" = 0 ]; then
    echo "  ${GREEN}ok${RESET}    all ${#REQUIRED_COMMANDS[@]} commands present"
  fi
}

check_machine_state() {
  section "machine state"
  if [ "$(current_login_shell)" = "$FISH_PATH" ]; then
    ok "login shell is fish"
  else
    fail "login shell is $(current_login_shell), want $FISH_PATH"
  fi
  [ -d "$TPM_DIR" ] && ok "tpm present" || fail "tpm missing at ~/.tmux/plugins/tpm"
  [ -f "$OS_CONF" ] && ok "ghostty os.conf present" || warn "ghostty os.conf missing — converge creates it"

  # Font detection is flaky, so this only ever warns.
  if [ "$OS" = Darwin ]; then
    if ls "$HOME/Library/Fonts" /Library/Fonts 2>/dev/null | grep -qi 'JetBrainsMono.*Nerd'; then
      ok "JetBrainsMono Nerd Font installed"
    else
      warn "JetBrainsMono Nerd Font not found in font dirs"
    fi
  else
    if command -v fc-list >/dev/null && fc-list 2>/dev/null | grep -qi 'JetBrainsMono Nerd'; then
      ok "JetBrainsMono Nerd Font installed"
    else
      warn "JetBrainsMono Nerd Font not found via fc-list"
    fi
  fi
}

check_nvim_open() {
  [ "$OS" = Darwin ] || return 0
  section "nvim as default opener"
  if [ -d "$NVIM_OPEN_APP" ]; then
    ok "NvimOpen.app present"
  else
    fail "NvimOpen.app missing — converge builds it"
  fi
  if ! command -v duti >/dev/null; then
    fail "duti not on PATH — converge installs it via Brewfile"
    return
  fi
  local ext bad=0
  for ext in "${NVIM_OPEN_EXTENSIONS[@]}"; do
    if [ "$(duti -x "$ext" 2>/dev/null | tail -1)" = "$NVIM_OPEN_ID" ]; then
      OK_COUNT=$((OK_COUNT + 1))
    else
      fail ".$ext does not open in nvim — converge sets it"
      bad=1
    fi
  done
  if [ "$bad" = 0 ]; then
    echo "  ${GREEN}ok${RESET}    all ${#NVIM_OPEN_EXTENSIONS[@]} extensions open in nvim"
  fi
}

doctor() {
  echo "${BOLD}doctor${RESET} — $OS, repo at $DOTFILES"
  check_links
  check_commands
  check_machine_state
  check_nvim_open
  echo
  echo "${BOLD}$OK_COUNT ok, $WARN_COUNT warn, $FAIL_COUNT fail${RESET}"
  [ "$FAIL_COUNT" = 0 ]
}

converge() {
  echo "${BOLD}converge${RESET} — $OS, repo at $DOTFILES"
  install_packages
  install_gdtoolkit
  install_gdls
  make_links
  write_os_conf
  install_tpm
  setup_nvim_open
  set_login_shell
  echo
  echo "${BOLD}converge done — running doctor${RESET}"
  OK_COUNT=0 WARN_COUNT=0 FAIL_COUNT=0
  doctor
}

case "${1:-converge}" in
doctor) doctor ;;
converge) converge ;;
*)
  echo "usage: $0 [doctor]" >&2
  exit 2
  ;;
esac
