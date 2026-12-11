vim.opt.conceallevel = 2 -- for markdown

vim.pack.add {
  'https://github.com/windwp/nvim-autopairs',
  'https://github.com/tpope/vim-dadbod',
  'https://github.com/kristijanhusak/vim-dadbod-ui',
  'https://github.com/kristijanhusak/vim-dadbod-completion',
  'https://github.com/sindrets/diffview.nvim',
  'https://github.com/NeogitOrg/neogit',
  'https://github.com/mistweaverco/kulala.nvim',
}

require('nvim-autopairs').setup {}

-- vim-dadbod-ui
vim.g.db_ui_use_nerd_fonts = 1
vim.api.nvim_create_autocmd('FileType', {
  pattern = { 'dbout' },
  callback = function()
    vim.opt.foldenable = false
    -- Format JSON results (whole buffer or visual selection) and highlight as JSON
    vim.keymap.set('n', '<leader>jq', '<cmd>%!jq .<CR><cmd>set ft=json<CR>', { buf = 0, desc = 'Format results as JSON' })
    vim.keymap.set('x', '<leader>jq', ':!jq .<CR><cmd>set ft=json<CR>', { buf = 0, desc = 'Format selection as JSON' })
  end,
})

require('neogit').setup {}
vim.keymap.set('n', '<leader>g', '<cmd>:wa<CR><cmd>Neogit<CR>')

require('kulala').setup()

local pickers = require 'telescope.pickers'
local finders = require 'telescope.finders'

local find_http_files = function()
  pickers
    .new({}, {
      prompt_title = 'HTTP Files',
      finder = finders.new_oneshot_job { 'find', '.', '-name', '*.http', '-maxdepth', '1', '-exec', 'basename', '\\{\\}', '.po', '\\;' },
    })
    :find()
end

vim.api.nvim_create_user_command('KulalaFindHttpFiles', find_http_files, {})
vim.api.nvim_set_keymap('n', '<leader>sp', '<cmd>KulalaFindHttpFiles<CR>', { noremap = true, silent = true })
vim.api.nvim_create_autocmd('BufEnter', {
  desc = 'Setup Kulala keymaps',
  pattern = '*.http',
  callback = function()
    vim.api.nvim_buf_set_keymap(0, 'n', '<leader>k', '<cmd>lua require("kulala").run()<CR>', {})
  end,
})

local run_yarn_script = function()
  local pkg_path = vim.fs.find('package.json', { upward = true, path = vim.fn.expand '%:p:h' })[1]
  if not pkg_path then
    vim.notify('No package.json found', vim.log.levels.WARN)
    return
  end
  local ok, pkg = pcall(vim.json.decode, table.concat(vim.fn.readfile(pkg_path), '\n'))
  if not ok or type(pkg.scripts) ~= 'table' then
    vim.notify('No scripts in package.json', vim.log.levels.WARN)
    return
  end
  local names = vim.tbl_keys(pkg.scripts)
  table.sort(names)
  vim.ui.select(names, {
    prompt = 'yarn run',
    format_item = function(name)
      return name .. '  →  ' .. pkg.scripts[name]
    end,
  }, function(choice)
    if not choice then
      return
    end
    vim.cmd('split | terminal cd ' .. vim.fn.shellescape(vim.fs.dirname(pkg_path)) .. ' && yarn ' .. choice)
  end)
end

vim.api.nvim_create_user_command('YarnRun', run_yarn_script, {})
vim.keymap.set('n', '<leader>yr', run_yarn_script, { desc = 'Run yarn script' })
