vim.g.mapleader = ' '
vim.g.maplocalleader = ' '
vim.opt.number = true

vim.opt.mouse = 'a'

vim.opt.showmode = false

-- Experimental built-in message/cmdline UI (replaces noice.nvim); progress
-- messages go to the floating msg window, everything else to the cmdline
require('vim._core.ui2').enable {
  msg = { targets = { default = 'cmd', progress = 'msg' } },
}
vim.opt.messagesopt:append { 'pager:<CR>', 'timeout:4000' }

vim.opt.clipboard = 'unnamedplus'

vim.opt.breakindent = true

vim.opt.undofile = true

-- Per-repo config: load .nvim.lua from repo root (prompts to trust unseen files)
vim.opt.exrc = true

vim.opt.ignorecase = true
vim.opt.smartcase = true

vim.opt.signcolumn = 'yes'

vim.opt.updatetime = 250
vim.opt.timeoutlen = 300

vim.opt.splitright = true
vim.opt.splitbelow = true

vim.opt.list = true
vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }

vim.opt.inccommand = 'split'

vim.opt.cursorline = true
-- Highlight only the current line's number, not the whole row — avoids an opaque
-- CursorLine block over Ghostty's transparent background image
vim.opt.cursorlineopt = 'number'

vim.opt.scrolloff = 15

vim.opt.relativenumber = true
vim.opt.tabstop = 4
vim.opt.hlsearch = true

vim.o.foldmethod = 'expr'
vim.o.foldexpr = vim.treesitter.foldexpr
vim.o.foldtext = ''
vim.opt.foldlevelstart = 100

-- Reload buffers edited outside nvim (e.g. by Claude Code in another pane);
-- since 0.13 this is driven by file system watchers, no :checktime needed
vim.o.autoread = true
vim.api.nvim_create_autocmd('FileChangedShellPost', {
  group = vim.api.nvim_create_augroup('autoread-notify', { clear = true }),
  callback = function(args)
    vim.notify('Reloaded ' .. vim.fn.fnamemodify(args.file, ':~:.'), vim.log.levels.INFO)
  end,
})

local function region_foldexpr()
  local line = vim.fn.getline(vim.v.lnum)
  if line:match '^%s*//.*#region' or line:match '^%s*/%*.*#region' then
    return '>1'
  elseif line:match '^%s*//.*#endregion' or line:match '^%s*/%*.*#endregion' then
    return '<1'
  else
    return '='
  end
end

-- Add #region folding support for supported languages
vim.api.nvim_create_autocmd('FileType', {
  -- C# is handled by LSP folding (see lua/lsp.lua); Roslyn reports #region as a fold.
  pattern = { 'typescript', 'javascript', 'typescriptreact', 'javascriptreact', 'c', 'cpp' },
  callback = function()
    vim.wo.foldmethod = 'expr'
    vim.wo.foldexpr = region_foldexpr
  end,
})
