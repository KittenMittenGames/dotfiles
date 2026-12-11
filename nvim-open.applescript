-- Source for ~/Applications/NvimOpen.app (macOS only) — see ADR 0002.
-- Converge compiles this with osacompile into a droplet that Launch Services
-- can use as a default opener; the droplet hands the files to nvim in a new
-- Ghostty window. Edit here, then re-run ./setup.sh to rebuild.
on open theFiles
	set fileArgs to ""
	repeat with f in theFiles
		set fileArgs to fileArgs & " " & quoted form of POSIX path of f
	end repeat
	do shell script "open -na Ghostty --args -e nvim" & fileArgs
end open

on run
	do shell script "open -na Ghostty --args -e nvim"
end run
