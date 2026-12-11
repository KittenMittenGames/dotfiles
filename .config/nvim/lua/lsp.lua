vim.pack.add {
  { src = 'https://github.com/mason-org/mason.nvim' },
}

require('mason').setup {}

-- C# LSP is owned by easy-dotnet.nvim (see lua/debugging.lua)

vim.lsp.inlay_hint.enable(true)

-- Use the language server's folding ranges when it provides them (Roslyn reports
-- #region / #endregion as folds, which treesitter can't see).
vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('lsp-folding', { clear = true }),
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if client and client:supports_method('textDocument/foldingRange') then
      local win = vim.api.nvim_get_current_win()
      vim.wo[win][0].foldmethod = 'expr'
      vim.wo[win][0].foldexpr = vim.lsp.foldexpr
      vim.wo[win][0].foldtext = vim.lsp.foldtext
    end
  end,
})

-- Enable every server that has a config on the runtimepath (lsp/*.lua)
local lsp_configs = {}

for _, f in pairs(vim.api.nvim_get_runtime_file('lsp/*.lua', true)) do
  local server_name = vim.fn.fnamemodify(f, ':t:r')
  table.insert(lsp_configs, server_name)
end

vim.lsp.enable(lsp_configs)

-- vim.lsp.buf.hover opens its float with no border and the transparent
-- NormalFloat, so hover text floats over the terminal image. Box it and point
-- it at the solid highlights. The float opens unfocused, so WinNew can't hand
-- us the window directly; we look for the window variable that
-- open_floating_preview stores on it right after nvim_open_win.
local function is_unstyled_hover_window(win)
  local is_hover = pcall(vim.api.nvim_win_get_var, win, 'textDocument/hover')
  local already_styled = pcall(vim.api.nvim_win_get_var, win, 'hover_styled')
  return is_hover and not already_styled
end

local function style_hover_window(win)
  vim.api.nvim_win_set_var(win, 'hover_styled', true)
  vim.api.nvim_win_set_config(win, { border = 'rounded' })
  vim.wo[win].winhighlight = 'NormalFloat:HoverNormal,FloatBorder:HoverBorder'
end

vim.api.nvim_create_autocmd('WinNew', {
  group = vim.api.nvim_create_augroup('lsp-hover-style', { clear = true }),
  callback = function()
    vim.schedule(function()
      for _, win in ipairs(vim.api.nvim_list_wins()) do
        if is_unstyled_hover_window(win) then
          style_hover_window(win)
        end
      end
    end)
  end,
})

vim.keymap.set('n', 'gd', vim.lsp.buf.definition, { desc = '[g]o to [d]efinition' })

vim.keymap.set('n', '<leader>i', function()
  vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
end, { desc = 'Toggle inlay hints' })

vim.keymap.set('v', 'f', function()
  local start_pos = vim.api.nvim_buf_get_mark(0, '<')
  local end_pos = vim.api.nvim_buf_get_mark(0, '>')
  vim.lsp.buf.format {
    range = {
      ['start'] = { line = start_pos[1] - 1, character = start_pos[2] },
      ['end'] = { line = end_pos[1] - 1, character = end_pos[2] },
    },
  }
end, { desc = 'Format selection', silent = true })

vim.keymap.set('n', 'gro', function()
  vim.lsp.buf.code_action {
    context = {
      only = { 'source.organizeImports' },
      diagnostics = {},
    },
    apply = true,
  }
end, { desc = 'Organize Imports' })

vim.keymap.set('n', 'gru', function()
  vim.lsp.buf.code_action {
    context = {
      ---@diagnostic disable-next-line: assign-type-mismatch
      only = { 'source.removeUnused' },
      diagnostics = {},
    },
    apply = true,
  }
end, { desc = 'Remove Unused' })
