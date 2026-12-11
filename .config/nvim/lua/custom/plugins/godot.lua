-- Godot-specific editor behaviour. The other two Godot pieces live in the
-- repo's central lists by convention: the GDScript LSP (gdls, standalone; editor
-- :6005 as fallback) in lsp/gdscript.lua (auto-enabled) and the `gdformat` formatter + `gdscript`/`gdshader`
-- treesitter parsers in lua/plugins.lua.

-- .gdshader / .gdshaderinc aren't in Neovim's built-in filetype table. Once the
-- filetype is set, the generic treesitter FileType autocmd in plugins.lua turns
-- on highlighting (the gdshader parser is installed there).
vim.filetype.add {
  extension = {
    gdshader = 'gdshader',
    gdshaderinc = 'gdshader',
  },
}

-- Debugging: the Godot editor exposes a DAP server on 127.0.0.1:6006 while it is
-- open (Editor Settings > Network > Debug Adapter). nvim-dap is set up in
-- lua/debugging.lua, which init.lua requires before this module.
local dap = require 'dap'

dap.adapters.godot = {
  type = 'server',
  host = '127.0.0.1',
  port = 6006,
}

dap.configurations.gdscript = {
  {
    type = 'godot',
    request = 'launch',
    name = 'Launch scene',
    project = '${workspaceFolder}',
  },
}

-- External-editor round-trip: register this instance's server socket under a
-- per-project key so scripts/godot-nvim can jump *this* nvim to a file/line
-- when you click a script or a stack-trace line in the Godot editor. Keyed by
-- project root so multiple nvim/Godot pairs don't collide. The launcher reads
-- the same file — keep the '/'->'%' escaping in sync with it.
local project = vim.fs.dirname(vim.fs.find('project.godot', {
  upward = true,
  path = vim.uv.cwd(),
})[1] or '')
if project ~= '' then
  local dir = vim.fn.stdpath 'cache' .. '/godot-nvim'
  vim.fn.mkdir(dir, 'p')
  local f = io.open(dir .. '/' .. project:gsub('/', '%%'), 'w')
  if f then
    f:write(vim.v.servername)
    f:close()
  end
end
