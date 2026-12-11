-- SonarQube for IDE, bound to MAISA's SonarCloud org so diagnostics follow the
-- org's quality profile rather than Sonar's defaults. Token lives in
-- maisa-secrets.lua (vim.g.sonar_token), falling back to $SONAR_TOKEN.
-- See docs/adr/0003-sonarlint-as-sonar-source-of-truth.md for the display rules.
vim.pack.add {
  'https://gitlab.com/schrieveslaach/sonarlint.nvim',
}

local connection_id = 'maisa-sonarcloud'

local project_keys_by_root = {
  [vim.fs.normalize '~/Projects/MAISA/START'] = 'MiCHDevelopment_START',
}

local sonar_filetypes = { 'cs', 'typescript', 'typescriptreact', 'javascript', 'javascriptreact' }
local sonar_extensions = { cs = true, ts = true, tsx = true, js = true, jsx = true }

local function analyzer(jar)
  return vim.fn.expand('$MASON/share/sonarlint-analyzers/' .. jar)
end

-- Upstream (as of 2026-01) looks up a serverUrl for these notifications, which
-- SonarCloud connections don't have, so both handlers crash on a nil concat.
-- Same behaviour minus the url until that's fixed.
local connected_mode = require 'sonarlint.connected_mode'
connected_mode.notify_connection_result = function(_, params, ctx)
  if params.success then
    connected_mode._connected_clients[ctx.client_id] = 'connected'
  else
    connected_mode._connected_clients[ctx.client_id] = 'failed-connection'
    vim.notify_once('SonarCloud: cannot connect (' .. params.connectionId .. '): ' .. tostring(params.reason), vim.log.levels.ERROR)
  end
end
connected_mode.notify_invalid_token = function(_, params)
  vim.notify('SonarCloud: invalid token for ' .. params.connectionId .. '. Set vim.g.sonar_token in maisa-secrets.lua', vim.log.levels.WARN)
end

local severity = vim.diagnostic.severity

-- The server reports every issue as WARN. Sonar's own impact scale (INFO=0 ..
-- BLOCKER=4) plus the new-code flag carry the signal that matters for the
-- quality gate, so severity is derived from those instead.
local function severity_from_sonar(lsp_diagnostic)
  local data = lsp_diagnostic.data or {}
  if data.isOnNewCode == false then
    return severity.HINT
  end
  local impact = data.impactSeverity or 2
  if impact >= 3 then
    return severity.WARN
  elseif impact == 2 then
    return severity.INFO
  end
  return severity.HINT
end

local analyzed_uris = {}

local function on_publish_diagnostics(err, result, ctx)
  for _, diagnostic in ipairs(result.diagnostics) do
    diagnostic.severity = severity_from_sonar(diagnostic)
  end
  analyzed_uris[result.uri] = true
  return vim.lsp.diagnostic.on_publish_diagnostics(err, result, ctx)
end

require('sonarlint').setup {
  connected = {
    get_credentials = function()
      local token = vim.g.sonar_token or vim.fn.getenv 'SONAR_TOKEN'
      if token == vim.NIL or token == '' then
        return vim.NIL
      end
      return token
    end,
  },
  server = {
    cmd = {
      'sonarlint-language-server',
      '-stdio',
      '-analyzers',
      -- C# runs through the omnisharp bridge; the Roslyn jars go in init_options, not here
      analyzer 'sonarlintomnisharp.jar',
      analyzer 'sonarjs.jar',
      analyzer 'sonartext.jar',
    },
    init_options = {
      omnisharpDirectory = vim.fn.expand '$MASON/packages/sonarlint-language-server/extension/omnisharp',
      -- The server needs both C# paths or it skips C# entirely, and in connected
      -- mode it picks the enterprise one itself. Pointing both at the open-source
      -- jar keeps Sonar's commercial C# rules (csharpenterprise.jar) out of the picture.
      csharpOssPath = analyzer 'sonarcsharp.jar',
      csharpEnterprisePath = analyzer 'sonarcsharp.jar',
    },
    settings = {
      sonarlint = {
        connectedMode = {
          connections = {
            -- the plugin iterates this list unconditionally, so it must exist even when empty
            sonarqube = {},
            sonarcloud = {
              {
                connectionId = connection_id,
                region = 'EU',
                organizationKey = 'michdevelopment',
                disableNotifications = false,
              },
            },
          },
        },
      },
    },
    before_init = function(params, config)
      config.handlers['textDocument/publishDiagnostics'] = on_publish_diagnostics
      local project_key = project_keys_by_root[vim.fs.normalize(params.rootPath or '')]
      if project_key then
        config.settings.sonarlint.connectedMode.project = {
          connectionId = connection_id,
          projectKey = project_key,
        }
      end
    end,
  },
  filetypes = sonar_filetypes,
}

local function is_sonar_namespace(ns)
  return vim.diagnostic.get_namespace(ns).name:match 'sonarlint' ~= nil
end

local function sonar_diagnostics(bufnr)
  return vim.tbl_filter(function(d)
    return is_sonar_namespace(d.namespace)
  end, vim.diagnostic.get(bufnr))
end

local function sonar_attached(bufnr)
  return #vim.lsp.get_clients { name = 'sonarlint.nvim', bufnr = bufnr } > 0
end

local function style_sonar_namespace(client)
  vim.diagnostic.config({
    signs = { text = { [severity.WARN] = 'S', [severity.INFO] = 'S', [severity.HINT] = 'S' } },
    virtual_text = { current_line = false, prefix = 'S', severity = { min = severity.WARN } },
  }, vim.lsp.diagnostic.get_namespace(client.id))
end

-- START's Directory.Build.props pulls SonarAnalyzer.CSharp into Roslyn, so
-- every C# Sonar issue arrives twice. SonarLint's copy carries the org profile
-- and the new-code flag, so Roslyn's S-codes are dropped while SonarLint is on the buffer.
local function drop_roslyn_sonar_duplicates(client)
  if client.sonar_dedupe_installed then
    return
  end
  client.sonar_dedupe_installed = true
  local method = 'textDocument/diagnostic'
  local inner = client.handlers[method] or vim.lsp.handlers[method]
  client.handlers[method] = function(err, result, ctx)
    if result and result.items and sonar_attached(ctx.bufnr) then
      result.items = vim.tbl_filter(function(item)
        return not (type(item.code) == 'string' and item.code:match '^S%d+$')
      end, result.items)
    end
    return inner(err, result, ctx)
  end
end

vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('sonar-diagnostics', { clear = true }),
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if not client then
      return
    end
    if client.name == 'sonarlint.nvim' then
      style_sonar_namespace(client)
    elseif client.name == 'easy_dotnet' then
      drop_roslyn_sonar_duplicates(client)
    end
  end,
})

local function git(root, args)
  local result = vim.system(vim.list_extend({ 'git' }, args), { cwd = root, text = true }):wait()
  if result.code ~= 0 then
    return nil
  end
  return vim.trim(result.stdout or '')
end

local function files_changed_on_branch(root)
  local base_ref = git(root, { 'rev-parse', '--abbrev-ref', 'origin/HEAD' }) or 'origin/main'
  local base = git(root, { 'merge-base', base_ref, 'HEAD' })
  if not base then
    return nil, 'cannot find merge-base with ' .. base_ref
  end
  local changed = git(root, { 'diff', '--name-only', '--diff-filter=ACMR', base }) or ''
  local untracked = git(root, { 'ls-files', '--others', '--exclude-standard' }) or ''
  local files = {}
  for _, rel in ipairs(vim.split(changed .. '\n' .. untracked, '\n', { trimempty = true })) do
    if sonar_extensions[vim.fn.fnamemodify(rel, ':e')] then
      table.insert(files, vim.fs.joinpath(root, rel))
    end
  end
  return files
end

local function qf_type(diagnostic_severity)
  return ({ [severity.ERROR] = 'E', [severity.WARN] = 'W', [severity.INFO] = 'I', [severity.HINT] = 'N' })[diagnostic_severity]
end

local last_scan_bufs = {}

local function report_branch_issues(bufs, include_old_code, unanalysed)
  local items = {}
  for _, buf in ipairs(bufs) do
    for _, d in ipairs(sonar_diagnostics(buf)) do
      local data = (d.user_data and d.user_data.lsp and d.user_data.lsp.data) or {}
      if include_old_code or data.isOnNewCode ~= false then
        table.insert(items, {
          bufnr = buf,
          lnum = d.lnum + 1,
          col = d.col + 1,
          end_lnum = d.end_lnum and d.end_lnum + 1 or nil,
          end_col = d.end_col and d.end_col + 1 or nil,
          type = qf_type(d.severity),
          text = string.format('%s%s %s', tostring(d.code), data.hasQuickFix and ' [fix]' or '', d.message),
        })
      end
    end
  end
  table.sort(items, function(a, b)
    if a.bufnr ~= b.bufnr then
      return a.bufnr < b.bufnr
    end
    return a.lnum < b.lnum
  end)
  local scope = include_old_code and 'all code' or 'new code'
  vim.fn.setqflist({}, ' ', { title = ('Sonar: branch vs main (%s)'):format(scope), items = items })
  local summary = ('Sonar: %d issues on %s across %d files'):format(#items, scope, #bufs)
  if unanalysed > 0 then
    summary = summary .. (' (%d files not analysed in time)'):format(unanalysed)
  end
  vim.notify(summary, unanalysed > 0 and vim.log.levels.WARN or vim.log.levels.INFO)
  if #items > 0 then
    vim.cmd.copen()
  end
end

local function sonar_branch(opts)
  local root = vim.fs.root(0, '.git') or vim.fn.getcwd()
  local files, err = files_changed_on_branch(root)
  if not files then
    vim.notify('Sonar: ' .. err, vim.log.levels.ERROR)
    return
  end
  if #files == 0 then
    vim.notify('Sonar: no C#/TS/JS files changed on this branch', vim.log.levels.INFO)
    return
  end

  local bufs, pending = {}, {}
  for _, file in ipairs(files) do
    local buf = vim.fn.bufadd(file)
    if not vim.api.nvim_buf_is_loaded(buf) then
      pending[vim.uri_from_fname(file)] = true
      vim.fn.bufload(buf)
    end
    vim.bo[buf].buflisted = true
    table.insert(bufs, buf)
  end
  last_scan_bufs = bufs
  vim.notify(('Sonar: analysing %d files…'):format(#files), vim.log.levels.INFO)

  -- The server analyses one file at a time (C# takes seconds each), so wait
  -- while results keep arriving and give up only after a quiet minute.
  local last_progress = vim.uv.now()
  local function poll()
    for uri in pairs(pending) do
      if analyzed_uris[uri] then
        pending[uri] = nil
        last_progress = vim.uv.now()
      end
    end
    if vim.tbl_isempty(pending) or vim.uv.now() - last_progress > 60000 then
      report_branch_issues(bufs, opts.bang, vim.tbl_count(pending))
    else
      vim.defer_fn(poll, 500)
    end
  end
  poll()
end

vim.api.nvim_create_user_command('SonarBranch', sonar_branch, {
  bang = true,
  desc = 'Sonar issues in files changed vs main -> quickfix (! includes old-code issues)',
})

local function apply_sonar_quick_fixes(buf)
  local client = vim.lsp.get_clients({ name = 'sonarlint.nvim', bufnr = buf })[1]
  if not client then
    return 0, {}
  end
  local fixable = vim.tbl_filter(function(d)
    local data = d.user_data and d.user_data.lsp and d.user_data.lsp.data
    return data and data.hasQuickFix
  end, sonar_diagnostics(buf))
  -- bottom-up so an applied edit doesn't shift the ranges still to be fixed
  table.sort(fixable, function(a, b)
    if a.lnum ~= b.lnum then
      return a.lnum > b.lnum
    end
    return a.col > b.col
  end)

  local applied, skipped = 0, {}
  for _, d in ipairs(fixable) do
    local lsp_diagnostic = d.user_data.lsp
    local response = client:request_sync('textDocument/codeAction', {
      textDocument = { uri = vim.uri_from_bufnr(buf) },
      range = lsp_diagnostic.range,
      context = { diagnostics = { lsp_diagnostic }, only = { 'quickfix' } },
    }, 5000, buf)
    local fixes = vim.tbl_filter(function(action)
      return action.edit ~= nil
    end, (response and response.result) or {})
    if #fixes == 1 then
      vim.lsp.util.apply_workspace_edit(fixes[1].edit, client.offset_encoding)
      applied = applied + 1
    else
      local titles = vim.tbl_map(function(fix)
        return fix.title:gsub('^SonarQube: ', '')
      end, fixes)
      table.insert(
        skipped,
        ('%s:%d %s -> %s'):format(
          vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ':t'),
          d.lnum + 1,
          tostring(d.code),
          #fixes == 0 and 'no fix offered' or table.concat(titles, ' | ')
        )
      )
    end
  end
  return applied, skipped
end

vim.api.nvim_create_user_command('SonarFix', function(opts)
  local bufs = opts.bang and last_scan_bufs or { vim.api.nvim_get_current_buf() }
  if opts.bang and #bufs == 0 then
    vim.notify('Sonar: run :SonarBranch first', vim.log.levels.WARN)
    return
  end
  local applied, skipped = 0, {}
  for _, buf in ipairs(bufs) do
    if vim.api.nvim_buf_is_loaded(buf) then
      local buf_applied, buf_skipped = apply_sonar_quick_fixes(buf)
      applied = applied + buf_applied
      vim.list_extend(skipped, buf_skipped)
    end
  end
  local lines = { ('Sonar: applied %d quick fixes (buffers left unsaved)'):format(applied) }
  if #skipped > 0 then
    table.insert(lines, 'Needs a manual pick:')
    vim.list_extend(lines, skipped)
  end
  vim.notify(table.concat(lines, '\n'), #skipped > 0 and vim.log.levels.WARN or vim.log.levels.INFO)
end, {
  bang = true,
  desc = 'Apply unambiguous Sonar quick fixes in this buffer (! every buffer from the last :SonarBranch)',
})
