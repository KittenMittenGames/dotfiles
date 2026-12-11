-- The plugin's default terminal-mode mappings use Vim's <C-w>: terminal escape,
-- which Neovim doesn't have — the keys get typed literally into the running
-- program. So disable all built-in mappings and define Neovim-correct ones here.
vim.g.tmux_navigator_no_mappings = 1

vim.pack.add {
  'https://github.com/christoomey/vim-tmux-navigator',
}

local dirs = { h = 'Left', j = 'Down', k = 'Up', l = 'Right' }
for key, dir in pairs(dirs) do
  vim.keymap.set('n', '<C-' .. key .. '>', '<cmd>TmuxNavigate' .. dir .. '<CR>', { desc = 'Move focus to the ' .. dir:lower() .. ' window/pane' })
  vim.keymap.set('t', '<C-' .. key .. '>', [[<C-\><C-n><cmd>TmuxNavigate]] .. dir .. '<CR>', { desc = 'Move focus to the ' .. dir:lower() .. ' window/pane' })
end
vim.keymap.set('n', [[<C-\>]], '<cmd>TmuxNavigatePrevious<CR>', { desc = 'Move focus to the previous window/pane' })
