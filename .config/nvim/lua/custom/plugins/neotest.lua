-- neotest: run tests from the buffer and see results inline — pass/fail marks
-- per test, failure messages surfaced as diagnostics on the failing line.
-- See docs/adr/0002-neotest-for-test-running.md.
--
-- Adapters:
--   * neotest-jest for TS/JS (CRA frontends run jest through react-scripts)
--   * easy-dotnet's bundled adapter for C# — reuses the cached solution and
--     testrunner state; requires test_runner.neotest_integration = true in
--     the easy-dotnet setup (lua/debugging.lua)

vim.pack.add {
  'https://github.com/nvim-neotest/neotest',
  'https://github.com/nvim-neotest/neotest-jest',
}

local neotest = require 'neotest'

neotest.setup {
  adapters = {
    require 'neotest-jest' {
      -- CRA embeds the jest config inside react-scripts, so run tests through
      -- the package's npm script; CI=true forces a single non-watch run
      jestCommand = 'npm test --',
      env = { CI = 'true' },
      -- run from the package that owns the test file — the repo-root
      -- package.json (e.g. START's) has no test script
      cwd = function(path)
        return vim.fs.root(path, 'package.json')
      end,
    },
    require 'easy-dotnet.neotest',
  },
  -- inline pass/fail marks next to each test, on top of the failure
  -- diagnostics neotest sets by default
  status = { virtual_text = true },
}

vim.keymap.set('n', '<leader>tt', function()
  neotest.run.run()
end, { desc = '[T]est nearest [t]est' })

vim.keymap.set('n', '<leader>tf', function()
  neotest.run.run(vim.fn.expand '%')
end, { desc = '[T]est [f]ile' })

vim.keymap.set('n', '<leader>tl', function()
  neotest.run.run_last()
end, { desc = '[T]est run [l]ast' })

-- C# only for now: easy-dotnet routes this to netcoredbg; jest would need a
-- js dap adapter we haven't set up
vim.keymap.set('n', '<leader>td', function()
  neotest.run.run { strategy = 'dap' }
end, { desc = '[T]est [d]ebug nearest' })

vim.keymap.set('n', '<leader>to', function()
  neotest.output.open { enter = true, auto_close = true }
end, { desc = '[T]est [o]utput' })

vim.keymap.set('n', '<leader>ts', function()
  neotest.summary.toggle()
end, { desc = '[T]est [s]ummary tree' })
