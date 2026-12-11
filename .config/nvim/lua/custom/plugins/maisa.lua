vim.keymap.set('n', '<leader>G', function()
  local json = vim.fn.system 'gh pr view --json url'
  local url = vim.fn.json_decode(json).url
  vim.fn.system('open ' .. url)
end)

vim.keymap.set('n', '<leader>J', function()
  local branchName = vim.fn.system 'git rev-parse --abbrev-ref HEAD'
  local jira = branchName.gsub(branchName, '_.*', '')
  vim.fn.system('open https://micollabhub.atlassian.net/browse/' .. jira)
end)

-- DBUI connections live in maisa-secrets.lua (gitignored — contains credentials)

-- :StartTicket <JIRA-KEY> — pull latest main, branch off it named after the
-- ticket, then launch Claude Code with the /start-ticket skill so it fetches
-- the ticket and grills the implementation plan (see ~/.claude/skills/start-ticket).

local function run(cmd, cwd)
  local result = vim.system(cmd, { cwd = cwd, text = true }):wait()
  return result.code == 0, vim.trim((result.stderr or '') ~= '' and result.stderr or (result.stdout or ''))
end

local function start_ticket(ticket)
  ticket = vim.trim(ticket)
  if ticket == '' then
    vim.notify('StartTicket: no ticket given', vim.log.levels.ERROR)
    return
  end

  local cwd = vim.fn.getcwd()

  -- A running Claude terminal would swallow the new args, so refuse instead.
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buftype == 'terminal' and vim.api.nvim_buf_get_name(buf):match 'claude' then
      vim.notify('StartTicket: close the existing Claude Code session first', vim.log.levels.ERROR)
      return
    end
  end

  local ok, out = run({ 'git', 'status', '--porcelain' }, cwd)
  if not ok then
    vim.notify('StartTicket: not a git repo? ' .. out, vim.log.levels.ERROR)
    return
  end
  if out ~= '' then
    vim.notify('StartTicket: working tree is dirty — commit or stash first', vim.log.levels.ERROR)
    return
  end

  local steps = {
    { 'git', 'switch', 'main' },
    { 'git', 'pull', '--ff-only' },
  }
  for _, cmd in ipairs(steps) do
    local success, msg = run(cmd, cwd)
    if not success then
      vim.notify('StartTicket: `' .. table.concat(cmd, ' ') .. '` failed: ' .. msg, vim.log.levels.ERROR)
      return
    end
  end

  -- Reuse the branch if it already exists (picking work back up), else create it.
  local exists = run({ 'git', 'show-ref', '--verify', '--quiet', 'refs/heads/' .. ticket }, cwd)
  local success, msg
  if exists then
    success, msg = run({ 'git', 'switch', ticket }, cwd)
  else
    success, msg = run({ 'git', 'switch', '-c', ticket }, cwd)
  end
  if not success then
    vim.notify('StartTicket: could not switch to ' .. ticket .. ': ' .. msg, vim.log.levels.ERROR)
    return
  end

  vim.notify('On branch ' .. ticket .. ' (fresh from main) — launching Claude Code')
  require('claudecode.terminal').open({}, ("'/start-ticket %s'"):format(ticket))
end

vim.api.nvim_create_user_command('StartTicket', function(opts)
  start_ticket(opts.args)
end, { nargs = 1, desc = 'Pull main, branch for a Jira ticket, and launch Claude Code on it' })

vim.keymap.set('n', '<leader>at', function()
  vim.ui.input({ prompt = 'Jira ticket: ' }, function(input)
    if input then
      start_ticket(input)
    end
  end)
end, { desc = 'Cl[a]ude start [t]icket' })
