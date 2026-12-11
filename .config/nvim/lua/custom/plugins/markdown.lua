vim.pack.add {
  'https://github.com/MeanderingProgrammer/render-markdown.nvim',
  'https://github.com/ellisonleao/glow.nvim',
  -- community-maintained fork (epwalsh/obsidian.nvim is unmaintained)
  'https://github.com/obsidian-nvim/obsidian.nvim',
}

-- In-buffer rendering while editing (headers, bullets, tables, checkboxes)
require('render-markdown').setup {}

-- Full reading-mode preview in a float, rendered by the glow CLI
require('glow').setup {
  border = 'rounded',
  style = 'dark',
  width_ratio = 0.8,
  height_ratio = 0.8,
}
vim.keymap.set('n', '<leader>p', ':Glow<CR>', { desc = 'Markdown [P]review (glow)' })

local vault = vim.fn.expand '~/Documents/Personal'

-- Vault-aware Obsidian integration: [[link]] completion via blink, gf to
-- follow links, telescope-backed pickers
require('obsidian').setup {
  legacy_commands = false,
  workspaces = {
    { name = 'personal', path = vault },
  },
  -- completion comes from the plugin's built-in obsidian-ls LSP server,
  -- which blink.cmp picks up through its 'lsp' source
  templates = {
    folder = 'Templates',
    date_format = '%Y-%m-%d',
    time_format = '%H:%M',
  },
  -- mirrors the Obsidian app's daily-notes settings (.obsidian/daily-notes.json)
  daily_notes = {
    folder = 'Daily Notes',
    date_format = '%Y-%m-%d',
    template = 'Daily Note.md',
  },
  -- render-markdown.nvim owns in-buffer styling; avoid double-rendering
  ui = { enable = false },
}

vim.keymap.set('n', '<leader>oo', '<cmd>Obsidian quick_switch<CR>', { desc = '[O]bsidian [O]pen note' })
vim.keymap.set('n', '<leader>on', '<cmd>Obsidian new<CR>', { desc = '[O]bsidian [N]ew note' })
vim.keymap.set('n', '<leader>os', '<cmd>Obsidian search<CR>', { desc = '[O]bsidian [S]earch' })
vim.keymap.set('n', '<leader>ob', '<cmd>Obsidian backlinks<CR>', { desc = '[O]bsidian [B]acklinks' })
vim.keymap.set('n', '<leader>od', '<cmd>Obsidian today<CR>', { desc = '[O]bsidian [D]aily note' })
vim.keymap.set('n', '<leader>ot', '<cmd>Obsidian tags<CR>', { desc = '[O]bsidian [T]ags' })

-- Open (or create) the vault note for the Jira ticket named in the current
-- git branch, e.g. branch "feature/MIREAD-123-foo" -> MAISA/MIREAD-123.md
local function open_jira_branch_note()
  local branch = vim.trim(vim.fn.system 'git rev-parse --abbrev-ref HEAD')
  if vim.v.shell_error ~= 0 then
    vim.notify('Not in a git repository', vim.log.levels.WARN)
    return
  end
  local key = branch:upper():match '%u%u+%-%d+'
  if not key then
    vim.notify('No Jira key in branch: ' .. branch, vim.log.levels.WARN)
    return
  end
  local note = vim.fs.joinpath(vault, 'MAISA', key .. '.md')
  if vim.fn.filereadable(note) == 0 then
    vim.fn.writefile({
      '# ' .. key,
      '',
      '[Jira](https://micollabhub.atlassian.net/browse/' .. key .. ')',
      'Branch: `' .. branch .. '`',
      '',
      '## Notes',
      '',
    }, note)
  end
  vim.cmd.edit(note)
end
vim.keymap.set('n', '<leader>oj', open_jira_branch_note, { desc = '[O]bsidian [J]ira note for branch' })

local function open_in_obsidian_app(path)
  vim.ui.open('obsidian://open?path=' .. vim.uri_encode(path, 'rfc2396'))
end

local function with_extension_of(source_path, name)
  local ext = vim.fn.fnamemodify(source_path, ':e')
  if ext == '' or vim.endswith(name, '.' .. ext) then
    return name
  end
  return name .. '.' .. ext
end

-- Copy or move, never symlink: Obsidian doesn't support file symlinks, doesn't
-- notice edits made to their targets, and they break Obsidian Sync.
local function add_to_vault_inbox(path, on_added)
  local prompt = vim.fs.basename(path) .. ' is outside the vault. Add it to Inbox by:'
  vim.ui.select({ 'Copy', 'Move' }, { prompt = prompt }, function(method)
    if not method then
      return
    end
    vim.ui.input({ prompt = 'Note name: ', default = vim.fs.basename(path) }, function(name)
      name = name and vim.trim(name) or ''
      if name == '' then
        return
      end
      local dest = vim.fs.joinpath(vault, 'Inbox', with_extension_of(path, name))
      if vim.uv.fs_stat(dest) then
        vim.notify('Already in vault: ' .. dest, vim.log.levels.WARN)
        return
      end
      local transfer = method == 'Copy' and vim.uv.fs_copyfile or vim.uv.fs_rename
      local ok, err = transfer(path, dest)
      if not ok then
        vim.notify(method .. ' into vault failed: ' .. err, vim.log.levels.ERROR)
        return
      end
      if method == 'Move' then
        local moved_buf = vim.api.nvim_get_current_buf()
        vim.cmd.edit(vim.fn.fnameescape(dest))
        vim.api.nvim_buf_delete(moved_buf, {})
      end
      on_added(dest)
    end)
  end)
end

local function open_current_file_in_obsidian()
  local path = vim.api.nvim_buf_get_name(0)
  if vim.bo.buftype ~= '' or path == '' then
    vim.notify('Current buffer is not a file', vim.log.levels.WARN)
    return
  end
  vim.cmd 'silent update'
  if vim.fs.relpath(vault, path) then
    open_in_obsidian_app(path)
  else
    add_to_vault_inbox(path, open_in_obsidian_app)
  end
end
vim.api.nvim_create_user_command('OpenInObsidian', open_current_file_in_obsidian, {
  desc = 'Open the current file in the Obsidian app, adding it to the vault first if needed',
})
vim.keymap.set('n', '<leader>oa', open_current_file_in_obsidian, { desc = '[O]bsidian open in [A]pp' })
