-- LSP progress in the corner; Roslyn solution loading is slow enough that
-- visible progress matters.
vim.pack.add {
  'https://github.com/j-hui/fidget.nvim',
}

require('fidget').setup {}
