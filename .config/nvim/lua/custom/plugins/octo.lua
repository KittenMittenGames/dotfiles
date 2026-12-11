-- GitHub PRs/issues in nvim (replaced ghlite.nvim; see git history for that config)
vim.pack.add {
  'https://github.com/pwntester/octo.nvim',
}

require('octo').setup {
  picker = 'telescope',
  default_merge_method = 'squash',
  -- Right side of review diffs uses the real file on disk when the PR branch
  -- is checked out, so LSP attaches and gd/references work there
  use_local_fs = true,
}

-- Make <leader><space> (toggle viewed) also advance to the next changed file,
-- so the review rhythm is: read -> comment -> <leader><space> -> next diff.
-- Octo binds callbacks from this table at buffer-creation time, so wrapping
-- here affects every review buffer created after startup.
local octo_mappings = require 'octo.mappings'
local orig_toggle_viewed = octo_mappings.toggle_viewed
octo_mappings.toggle_viewed = function()
  orig_toggle_viewed()
  octo_mappings.select_next_entry()
end

-- Entry points; everything else is buffer-local inside Octo buffers
-- (<localleader> mappings, :Octo actions picker)
vim.keymap.set('n', '<leader>up', '<cmd>Octo pr list<CR>', { desc = 'PR list' })
vim.keymap.set('n', '<leader>uc', '<cmd>Octo pr create<CR>', { desc = 'PR create from current branch' })
vim.keymap.set('n', '<leader>uv', '<cmd>Octo pr<CR>', { desc = 'PR view for current branch' })
vim.keymap.set('n', '<leader>ur', '<cmd>Octo review<CR>', { desc = 'PR review start/resume' })
vim.keymap.set('n', '<leader>us', '<cmd>Octo search<CR>', { desc = 'GitHub search' })

-- Local-only review notes: drop `REVIEW:`/`NOCOMMIT:` comments in code while
-- reading a diff, then collect them all into quickfix and work through them
vim.keymap.set('n', '<leader>uq', '<cmd>TodoQuickFix keywords=REVIEW,NOCOMMIT<CR>', { desc = 'Local review notes -> quickfix' })

-- In an Octo review, ask Claude (headless `claude -p`) to explain the diff of
-- the file under the cursor; the answer opens in a floating markdown buffer
local function claude_explain_current_change()
  local ok, reviews = pcall(require, 'octo.reviews')
  local review = ok and reviews.get_current_review() or nil
  if not review then
    vim.notify('Not in an Octo review (start one with <leader>ur)', vim.log.levels.WARN)
    return
  end
  local file = review.layout:get_current_file()
  if not file or not file.patch then
    vim.notify('No diff found for the current file', vim.log.levels.WARN)
    return
  end

  local prompt = table.concat({
    'Explain this change from a pull request diff, for a reviewer:',
    'what changed, why it was likely changed, and anything risky or surprising.',
    'Be concise; use short markdown sections.',
    '',
    'File: ' .. file.path,
    '',
    '```diff',
    file.patch,
    '```',
  }, '\n')

  vim.notify('Asking Claude about ' .. file.path .. '…')
  vim.system({ 'claude', '-p' }, { stdin = prompt }, function(out)
    vim.schedule(function()
      local text = (out.code == 0 and out.stdout ~= '') and out.stdout
        or ('Claude failed: ' .. (out.stderr or 'unknown error'))
      local buf = vim.api.nvim_create_buf(false, true)
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(text, '\n'))
      vim.bo[buf].filetype = 'markdown'
      vim.bo[buf].modifiable = false
      local width = math.min(100, math.floor(vim.o.columns * 0.8))
      local height = math.min(30, math.floor(vim.o.lines * 0.7))
      vim.api.nvim_open_win(buf, true, {
        relative = 'editor',
        width = width,
        height = height,
        col = math.floor((vim.o.columns - width) / 2),
        row = math.floor((vim.o.lines - height) / 2),
        style = 'minimal',
        border = 'rounded',
        title = ' Claude: ' .. file.path .. ' ',
      })
      vim.keymap.set('n', 'q', '<cmd>close<CR>', { buf = buf })
    end)
  end)
end
vim.keymap.set('n', '<leader>ae', claude_explain_current_change, { desc = 'Cl[a]ude [e]xplain change (review)' })

-- Namespace + cache for PR-comment diagnostics; declared up here so deleting
-- a pending comment (below) can prune them, populated by <leader>ut further down
local pr_comments_ns = vim.api.nvim_create_namespace 'pr_review_comments'
local pr_diags_by_file = nil ---@type table<string, vim.Diagnostic[]>|nil

-- After a pending comment is deleted on GitHub, drop its entry from the PR
-- quickfix list and its diagnostic (whichever is currently showing) so the
-- local views stay in sync without a refetch
local function prune_comment_views(root, path, line)
  local file = root .. '/' .. path

  local qf = vim.fn.getqflist { title = true, items = true }
  if qf.title:match '^PR #%d+' then
    local kept = vim.tbl_filter(function(item)
      return not (vim.api.nvim_buf_get_name(item.bufnr) == file and item.lnum == line)
    end, qf.items)
    if #kept < #qf.items then
      vim.fn.setqflist({}, 'r', { title = qf.title, items = kept })
    end
  end

  if pr_diags_by_file and pr_diags_by_file[file] then
    pr_diags_by_file[file] = vim.tbl_filter(function(d)
      return d.lnum ~= line - 1
    end, pr_diags_by_file[file])
    local buf = vim.fn.bufnr(file)
    if buf ~= -1 then
      vim.diagnostic.set(pr_comments_ns, buf, pr_diags_by_file[file])
    end
  end
end

-- Delete a pending review comment from the working file: with the cursor on
-- the line a comment refers to (visible as a diagnostic via <leader>ut),
-- <leader>ux deletes it immediately; anywhere else it lists your pending
-- comments (closest first) to pick from. Also prunes quickfix + diagnostics.
local function delete_pending_comment()
  local pr_out = vim.fn.system { 'gh', 'pr', 'view', '--json', 'number', '--jq', '.number' }
  if vim.v.shell_error ~= 0 then
    vim.notify('No PR found for the current branch', vim.log.levels.WARN)
    return
  end
  local pr_number = tonumber(vim.trim(pr_out))
  local repo_out = vim.trim(vim.fn.system { 'gh', 'repo', 'view', '--json', 'owner,name', '--jq', '.owner.login + " " + .name' })
  local owner, name = repo_out:match '(%S+) (%S+)'

  local query = [[
    query($owner: String!, $name: String!, $pr: Int!) {
      repository(owner: $owner, name: $name) {
        pullRequest(number: $pr) {
          reviews(first: 20, states: PENDING) {
            nodes {
              comments(first: 100) {
                nodes { id body path line originalLine }
              }
            }
          }
        }
      }
    }]]
  local json = vim.fn.system {
    'gh', 'api', 'graphql',
    '-f', 'query=' .. query,
    '-f', 'owner=' .. owner,
    '-f', 'name=' .. name,
    '-F', 'pr=' .. pr_number,
  }
  local ok, decoded = pcall(vim.json.decode, json)
  if not ok then
    vim.notify('Failed to fetch pending comments: ' .. json, vim.log.levels.ERROR)
    return
  end

  local pending = {}
  for _, review in ipairs(decoded.data.repository.pullRequest.reviews.nodes) do
    for _, c in ipairs(review.comments.nodes) do
      table.insert(pending, c)
    end
  end
  if #pending == 0 then
    vim.notify('No pending comments on PR #' .. pr_number, vim.log.levels.INFO)
    return
  end

  local root = vim.trim(vim.fn.system { 'git', 'rev-parse', '--show-toplevel' })
  local relpath = vim.fn.expand('%:p'):sub(#root + 2)
  local cursor = vim.api.nvim_win_get_cursor(0)[1]

  local function do_delete(c)
    local mutation = 'mutation($id: ID!) { deletePullRequestReviewComment(input: {id: $id}) { clientMutationId } }'
    local res = vim.fn.system { 'gh', 'api', 'graphql', '-f', 'query=' .. mutation, '-f', 'id=' .. c.id }
    if vim.v.shell_error ~= 0 then
      vim.notify('Failed to delete: ' .. res, vim.log.levels.ERROR)
      return
    end
    prune_comment_views(root, c.path, c.line or c.originalLine or 0)
    vim.notify('Deleted pending comment (' .. c.path .. ')')
  end

  -- comment exactly under the cursor: delete it without prompting
  for _, c in ipairs(pending) do
    if c.path == relpath and (c.line or c.originalLine) == cursor then
      do_delete(c)
      return
    end
  end

  -- closest-to-cursor first: same file beats other files, then line distance
  table.sort(pending, function(a, b)
    local a_here, b_here = a.path == relpath, b.path == relpath
    if a_here ~= b_here then
      return a_here
    end
    local a_line = a.line or a.originalLine or 0
    local b_line = b.line or b.originalLine or 0
    return math.abs(a_line - cursor) < math.abs(b_line - cursor)
  end)

  vim.ui.select(pending, {
    prompt = 'Delete pending comment:',
    format_item = function(c)
      return string.format('%s:%d  %s', c.path, c.line or c.originalLine or 0, c.body:gsub('\n', ' '):sub(1, 80))
    end,
  }, function(choice)
    if not choice then
      return
    end
    do_delete(choice)
  end)
end
vim.keymap.set('n', '<leader>ux', delete_pending_comment, { desc = 'Delete pending PR comment (completed)' })

-- Unresolved review threads on the current branch's PR, fetched via gh.
-- Returns (threads, pr_number, root) or nil; threads carry path/line and the
-- full comment chain. Shared by the quickfix and diagnostics views below.
local function fetch_unresolved_threads()
  local pr_out = vim.fn.system { 'gh', 'pr', 'view', '--json', 'number', '--jq', '.number' }
  if vim.v.shell_error ~= 0 then
    vim.notify('No PR found for the current branch', vim.log.levels.WARN)
    return nil
  end
  local pr_number = tonumber(vim.trim(pr_out))

  local repo_out = vim.trim(vim.fn.system { 'gh', 'repo', 'view', '--json', 'owner,name', '--jq', '.owner.login + " " + .name' })
  local owner, name = repo_out:match '(%S+) (%S+)'

  local query = [[
    query($owner: String!, $name: String!, $pr: Int!) {
      repository(owner: $owner, name: $name) {
        pullRequest(number: $pr) {
          reviewThreads(first: 100) {
            nodes {
              isResolved path line originalLine
              comments(first: 20) {
                nodes { body author { login } }
              }
            }
          }
        }
      }
    }]]
  local json = vim.fn.system {
    'gh', 'api', 'graphql',
    '-f', 'query=' .. query,
    '-f', 'owner=' .. owner,
    '-f', 'name=' .. name,
    '-F', 'pr=' .. pr_number,
  }
  local ok, decoded = pcall(vim.json.decode, json)
  if not ok then
    vim.notify('Failed to fetch PR comments: ' .. json, vim.log.levels.ERROR)
    return nil
  end

  local threads = {}
  for _, thread in ipairs(decoded.data.repository.pullRequest.reviewThreads.nodes) do
    if not thread.isResolved and #thread.comments.nodes > 0 then
      table.insert(threads, thread)
    end
  end
  local root = vim.trim(vim.fn.system { 'git', 'rev-parse', '--show-toplevel' })
  return threads, pr_number, root
end

-- Unresolved PR comments -> quickfix, so review feedback can be worked
-- through with :cnext (ghlite's old LoadComments, which octo doesn't provide)
local function pr_comments_to_quickfix()
  local threads, pr_number, root = fetch_unresolved_threads()
  if not threads then
    return
  end

  local items = {}
  for _, thread in ipairs(threads) do
    local c = thread.comments.nodes[1]
    table.insert(items, {
      filename = root .. '/' .. thread.path,
      lnum = thread.line or thread.originalLine or 1,
      text = '[' .. (c.author and c.author.login or 'ghost') .. '] ' .. c.body:gsub('\n', ' '),
    })
  end

  if #items == 0 then
    vim.notify('No unresolved comments on PR #' .. pr_number, vim.log.levels.INFO)
    return
  end
  vim.fn.setqflist({}, ' ', { title = 'PR #' .. pr_number .. ' comments', items = items })
  vim.cmd 'copen'
end
vim.keymap.set('n', '<leader>uu', pr_comments_to_quickfix, { desc = 'PR comments -> quickfix' })

-- Unresolved PR threads as INFO diagnostics on the real files: full thread in
-- the hover float, ]d/[d to walk them, gutter signs while editing. Toggles
-- off by clearing only this namespace, so LSP diagnostics are untouched.
-- (namespace + state are declared above delete_pending_comment, which prunes them)
local function apply_pr_diagnostics(bufnr)
  local diags = pr_diags_by_file and pr_diags_by_file[vim.api.nvim_buf_get_name(bufnr)]
  if diags then
    vim.diagnostic.set(pr_comments_ns, bufnr, diags)
  end
end

vim.api.nvim_create_autocmd('BufReadPost', {
  group = vim.api.nvim_create_augroup('pr_comment_diagnostics', {}),
  callback = function(ev)
    apply_pr_diagnostics(ev.buf)
  end,
})

local function toggle_pr_comment_diagnostics()
  if pr_diags_by_file then
    pr_diags_by_file = nil
    vim.diagnostic.reset(pr_comments_ns)
    vim.notify 'PR comment diagnostics hidden'
    return
  end

  local threads, pr_number, root = fetch_unresolved_threads()
  if not threads then
    return
  end
  if #threads == 0 then
    vim.notify('No unresolved comments on PR #' .. pr_number, vim.log.levels.INFO)
    return
  end

  pr_diags_by_file = {}
  for _, thread in ipairs(threads) do
    local body = {}
    for _, c in ipairs(thread.comments.nodes) do
      table.insert(body, '[' .. (c.author and c.author.login or 'ghost') .. '] ' .. c.body)
    end
    local file = root .. '/' .. thread.path
    pr_diags_by_file[file] = pr_diags_by_file[file] or {}
    table.insert(pr_diags_by_file[file], {
      lnum = (thread.line or thread.originalLine or 1) - 1,
      col = 0,
      message = table.concat(body, '\n'),
      severity = vim.diagnostic.severity.INFO,
      source = 'PR',
    })
  end

  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      apply_pr_diagnostics(buf)
    end
  end
  vim.notify('Showing unresolved comments from PR #' .. pr_number)
end
vim.keymap.set('n', '<leader>ut', toggle_pr_comment_diagnostics, { desc = 'PR comments as diagnostics (toggle)' })

-- Side-by-side diff of the current branch against the repo's default branch,
-- via diffview.nvim; complements Octo (whose `pr diff` is unified-only)
vim.keymap.set('n', '<leader>ud', function()
  local base = vim.fn.system('git symbolic-ref --short refs/remotes/origin/HEAD'):gsub('%s+$', '')
  if vim.v.shell_error ~= 0 or base == '' then
    base = 'origin/main'
  end
  vim.cmd('DiffviewOpen ' .. base .. '...HEAD')
end, { desc = 'Diff branch vs default branch (side-by-side)' })
