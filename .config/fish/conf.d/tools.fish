# Modern CLI tool integrations. Auto-sourced by fish.

if status is-interactive
    # fzf: Ctrl-T (files), Alt-C (cd), plus completions
    fzf --fish | source

    # zoxide: smarter cd -> `z <dir>` jumps, `zi` interactive
    zoxide init fish | source

    # atuin: takes over Ctrl-R with searchable, synced shell history
    # (sourced after fzf so its Ctrl-R binding wins; up-arrow stays native)
    atuin init fish --disable-up-arrow | source

    # starship: the prompt (config in ~/.config/starship.toml)
    starship init fish | source
end

# eza: modern ls with icons + git status
alias ls 'eza --icons --group-directories-first'
alias ll 'eza --icons --group-directories-first -la --git'
alias lt 'eza --icons --group-directories-first --tree --level=2'

# glow: pretty markdown in the terminal (nice for Obsidian notes)
abbr -a md 'glow -p'

# claude --ide attaches to the nvim IDE server in the current directory
# (<leader>ac in nvim opens the pane already wired up; this is for manual launches)
abbr -a ci 'claude --ide'

# fd as fzf's source (respects .gitignore, includes hidden, skips .git)
set -gx FZF_DEFAULT_COMMAND 'fd --hidden --strip-cwd-prefix --exclude .git'
set -gx FZF_CTRL_T_COMMAND "$FZF_DEFAULT_COMMAND"
set -gx FZF_ALT_C_COMMAND 'fd --type=d --hidden --strip-cwd-prefix --exclude .git'

# bat preview for file picking
set -gx FZF_CTRL_T_OPTS "--preview 'bat -n --color=always --line-range :500 {}'"

# Everforest Dark Hard palette for the fzf UI
set -gx FZF_DEFAULT_OPTS "--height 40% --layout reverse --border \
--color=bg+:#2e383c,bg:#1e2326,spinner:#83c092,hl:#7fbbb3 \
--color=fg:#d3c6aa,header:#7fbbb3,info:#dbbc7f,pointer:#83c092 \
--color=marker:#a7c080,fg+:#d3c6aa,prompt:#dbbc7f,hl+:#7fbbb3,border:#374145"

# bat: exact Everforest Dark theme (installed in ~/.config/bat/themes)
set -gx BAT_THEME "Everforest Dark"
