# Hand-rolled setup script over Nix, chezmoi, and stow

This repo serves exactly two machines (Apple Silicon work Mac + omarchy/Arch home box) with a small, mostly-portable config set, and the owner's workflow is "edit the live file, it takes effect immediately." We chose a single bash `setup.sh` (converge + doctor modes) with per-directory symlinks and native per-OS package lists (`Brewfile`, `packages.arch`) over the alternatives:

- **Nix/home-manager** solves packages + configs declaratively but breaks live-editing (store symlinks require a rebuild to apply), fights omarchy's pacman-owned tool stack, and its learning curve outweighs the payoff at two machines. Revisit if machine count grows or frequent rebuilds become a thing.
- **chezmoi** copies rather than symlinks, which also breaks the live-edit workflow; its templating power is unused because the OS-difference surface is tiny (handled by fish runtime branching and the ghostty `os.conf` seam).
- **GNU stow** was the incumbent (the repo was previously stowed wholesale). Its tree-folding turned `~/.config` into a single symlink into the repo, which made the repo the write-target for every app on the machine — untracked junk and a token-bearing `gh/hosts.yml` leaked in. Stow also only does links; a script is still needed for packages, login shell, and tpm.

Consequence: per-directory links (not the previous wholesale `~/.config` symlink) are load-bearing — omarchy owns parts of `~/.config` on Linux, and wholesale linking would clobber them.
