vim.pack.add {
  'https://github.com/stevearc/oil.nvim',
  'https://github.com/nvim-tree/nvim-web-devicons',
}

require('oil').setup {
  view_options = {
    show_hidden = true,
  },
  keymaps = {
    ['q'] = 'actions.close',
  },
}

vim.keymap.set('n', '<leader>f', '<cmd>Oil --float<cr>')
