# NvimOpen droplet + duti for "double-click opens nvim" on macOS

Finder can only hand files to GUI app bundles registered with Launch Services, so terminal nvim can't be a default opener directly. We chose a converge-built AppleScript droplet plus `duti` associations over the alternatives:

- **Neovide / VimR**: a GUI wrapper would work out of the box, but it's a second Neovim frontend to keep configured and doesn't land files in the terminal workflow (tmux, Ghostty) where everything else lives.
- **Associating Ghostty itself**: like Terminal.app, Ghostty *executes* an opened file rather than editing it — a non-starter.
- **Hand-maintained app bundle in Finder**: not reproducible; this repo's job is one-command converge.

How it works: `nvim-open.applescript` (repo root, tracked) is compiled by converge with `osacompile` into `~/Applications/NvimOpen.app`. The droplet forwards opened files to `open -na Ghostty --args -e nvim <files>` — a new Ghostty window running real nvim with the live config. Converge stamps a stable bundle id (`com.jojooatey.nvim-open`) into the Info.plist (osacompile doesn't set one, and `duti` needs it), re-signs ad hoc, registers with `lsregister`, then points each extension in `NVIM_OPEN_EXTENSIONS` at the droplet via `duti`. Doctor verifies the app exists and every extension still resolves to the bundle id — read-only, via `duti -x`.

Consequences:

- `duti` lives in the Brewfile only. It is deliberately **not** a required command — that list is the cross-machine contract, and this whole concern is mac-only machine state (the Linux box has no equivalent yet; `xdg-mime` would be the seam if wanted).
- The app is a build artifact, never tracked; the applescript source is the only thing in the repo. Editing the source and re-running converge rebuilds (mtime comparison).
- macOS resets some associations on OS updates; doctor catches that and converge re-asserts them.
