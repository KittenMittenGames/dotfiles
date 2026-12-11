# PATH lives here (tracked), not in machine-local fish_variables.
# -g = session scope, rebuilt each shell start; no universal-var state.
fish_add_path -g ~/.local/bin
if test (uname) = Darwin
    fish_add_path -g /Applications/Ghostty.app/Contents/MacOS
    # Homebrew's openjdk is keg-only; nothing else puts java on PATH
    fish_add_path -g /opt/homebrew/opt/openjdk/bin
end

if status is-interactive
    # Commands to run in interactive sessions can go here
end
