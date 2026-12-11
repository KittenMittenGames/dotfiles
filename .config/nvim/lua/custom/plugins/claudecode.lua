-- Claude Code IDE integration: nvim speaks the same WebSocket/MCP protocol as
-- the official VS Code extension, so Claude sees the current file/selection
-- and proposed edits open as native diffs here. Claude itself runs in a tmux
-- pane next to nvim (not in :terminal) so it survives :restart and nvim
-- crashes, gets restored by tmux-resurrect, and keeps its own TUI/scrollback.
vim.pack.add {
  'https://github.com/coder/claudecode.nvim',
}

require('claudecode').setup {
  terminal = {
    provider = 'none',
  },
  -- Diffs in their own tab so the current window layout is never disturbed;
  -- the tab closes on accept/deny and drops back to the original layout.
  diff_opts = {
    open_in_new_tab = true,
    hide_terminal_in_new_tab = true,
  },
}

local function tmux(args)
  return vim.system(vim.list_extend({ 'tmux' }, args), { text = true }):wait()
end

local function claude_pane()
  local panes = tmux({ 'list-panes', '-F', '#{pane_id} #{@claude_pane}' }).stdout or ''
  for pane_id, marker in panes:gmatch '(%%%d+) (%S*)' do
    if marker == '1' then
      return pane_id
    end
  end
end

local function focus_claude_pane()
  local pane = claude_pane()
  if pane then
    tmux { 'select-pane', '-t', pane }
  end
  return pane ~= nil
end

-- Open Claude in a right-hand tmux pane wired to this nvim's IDE server (the
-- same env the plugin's own terminal provider would set), or focus the pane if
-- one is already open in this window.
local function open_claude(extra_args)
  if not vim.env.TMUX then
    vim.notify('Claude Code pane requires tmux', vim.log.levels.WARN)
    return
  end
  if focus_claude_pane() then
    return
  end
  local port = require('claudecode').state.port
  local launch = port and string.format('ENABLE_IDE_INTEGRATION=true CLAUDE_CODE_SSE_PORT=%d claude', port) or 'claude --ide'
  if extra_args then
    launch = launch .. ' ' .. extra_args
  end
  local created = tmux { 'split-window', '-h', '-l', '40%', '-c', vim.fn.getcwd(), '-P', '-F', '#{pane_id}', launch }
  local pane_id = vim.trim(created.stdout or '')
  if pane_id == '' then
    vim.notify('Failed to open Claude pane: ' .. (created.stderr or ''), vim.log.levels.ERROR)
    return
  end
  tmux { 'set-option', '-p', '-t', pane_id, '@claude_pane', '1' }
end

vim.api.nvim_create_autocmd('User', {
  pattern = 'ClaudeCodeSendComplete',
  desc = 'Jump to the Claude pane after sending it context',
  callback = function()
    focus_claude_pane()
  end,
})

vim.keymap.set('n', '<leader>ac', open_claude, { desc = '[C]laude code open/focus pane' })
vim.keymap.set('n', '<leader>ar', function()
  open_claude '--resume'
end, { desc = 'Cl[a]ude [r]esume' })
vim.keymap.set('n', '<leader>ab', '<cmd>ClaudeCodeAdd %<cr>', { desc = 'Cl[a]ude add [b]uffer' })
vim.keymap.set('v', '<leader>as', '<cmd>ClaudeCodeSend<cr>', { desc = 'Cl[a]ude [s]end selection' })
vim.keymap.set('n', '<leader>aa', '<cmd>ClaudeCodeDiffAccept<cr>', { desc = 'Cl[a]ude diff [a]ccept' })
vim.keymap.set('n', '<leader>ad', '<cmd>ClaudeCodeDiffDeny<cr>', { desc = 'Cl[a]ude diff [d]eny' })
