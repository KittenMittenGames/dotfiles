# Dotfiles

Personal configuration shared between two machines — a work Mac (Apple Silicon, Homebrew) and a home Linux box (omarchy/Arch, pacman + yay). The repo's job is to make either machine "good to go" with one command.

## Language

**Adopted config**:
A config file or directory deliberately tracked in this repo and symlinked into place ($HOME or ~/.config) by the setup script. Anything not adopted lives outside the repo and is never linked.
_Avoid_: dotfile (too loose — plenty of dotfiles are deliberately not adopted)

**Required command**:
A command name (e.g. `fzf`, `sesh`) that must resolve on PATH on every machine. The single shared list of required commands is the contract for "good to go".
_Avoid_: package, dependency

**Package list**:
A per-OS install mechanism (`Brewfile` on macOS, `packages.arch` on omarchy) whose only purpose is satisfying the required-commands contract. Package lists may drift; the contract is what doctor checks.

**Doctor**:
The read-only verification mode (`setup.sh doctor`): checks links, required commands, and machine state without changing anything. Exits non-zero if the machine is not good to go.
_Avoid_: check, verify (as command names)

**Converge**:
Running plain `setup.sh`: install missing packages, create links, fix machine state, then run doctor. Idempotent — safe to re-run anytime.
_Avoid_: install, bootstrap

**OS seam**:
The per-OS override point inside a shared config that can't branch at runtime — e.g. ghostty's `config-file = ?os.conf`, where the setup script provides the machine's `os.conf`. Fish configs branch at runtime instead and need no seam.

## Flagged ambiguities

- **"Setup" vs "doctor"**: setup *changes* the machine, doctor *never* does. A check that mutates state belongs in converge, not doctor.

## Example dialogue

> **Dev:** ghostty is broken on the Linux box — it can't find `/opt/homebrew/bin/fish`.
> **Owner:** That's a mac-only setting living in the shared config. Move it behind the OS seam — into the mac's `os.conf` — or better, delete it if the login shell already handles it.
> **Dev:** Should I add `lazygit` to the Brewfile?
> **Owner:** Add it to the required commands first — that's the contract. Then satisfy it in *both* package lists, or doctor will flag the Linux box.
