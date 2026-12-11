-- gdls (https://github.com/kurushimee/gdls) is a standalone Rust port of Godot's
-- GDScript frontend speaking LSP over stdio, so it works without the Godot
-- editor open. It is a required command installed by setup.sh (cargo install).
-- If it is missing we fall back to the editor's built-in server on TCP
-- 127.0.0.1:6005, which only answers while the Godot editor is running.

-- Always hand gdls an explicit binary: without one it falls back to its
-- bundled stock API dump and stops reporting unknown identifiers. The
-- Homebrew cask only installs the .app bundle, so on mac we fall back to
-- the binary inside it.
local function godot_binary()
  for _, name in ipairs { 'godot4', 'godot' } do
    local path = vim.fn.exepath(name)
    if path ~= '' then
      return path
    end
  end
  local mac_app = '/Applications/Godot.app/Contents/MacOS/Godot'
  if vim.fn.executable(mac_app) == 1 then
    return mac_app
  end
end

return {
  cmd = function(dispatchers)
    if vim.fn.executable 'gdls' == 1 then
      return vim.lsp.rpc.start({ 'gdls' }, dispatchers)
    end
    vim.notify('gdls not on PATH — falling back to the Godot editor LSP on :6005', vim.log.levels.WARN)
    return vim.lsp.rpc.connect('127.0.0.1', 6005)(dispatchers)
  end,
  filetypes = { 'gdscript' },
  root_markers = { 'project.godot', '.git' },
  init_options = {
    godotBinaryPath = godot_binary(),
  },
  -- gdls serves diagnostics both ways: it pushes publishDiagnostics *and*
  -- advertises a pull provider, so each one lands in two namespaces
  -- (nvim.lsp.gdscript.N and nvim.lsp.gdscript.N.gdls) and renders twice. Drop
  -- the pull half rather than the push half so the editor fallback on :6005,
  -- which is push-only, reports diagnostics the same way.
  on_init = function(client)
    client.server_capabilities.diagnosticProvider = nil
  end,
}
