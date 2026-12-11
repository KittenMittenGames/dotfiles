# 0002 — neotest for in-buffer test running (TS + C#)

Date: 2026-07-15
Status: Accepted

## Context

Running tests meant leaving the editor (or the easy-dotnet test runner window
for C#), and results never landed next to the code. `lua/test.lua` already
proved the shape we want — results as `vim.diagnostic` entries on the test
lines — but it is a hand-rolled cargo-only runner: bespoke output parsing and
line-matching per framework doesn't scale to jest and dotnet, and it can't run
a single test.

## Decision

neotest (`custom/plugins/neotest.lua`) is the test-running frontend: run
nearest test / whole file, pass/fail marks inline, failure messages as
diagnostics. Frameworks plug in as adapters:

- **TS/JS**: `neotest-jest`, invoked as `npm test --` with `CI=true` because
  CRA frontends embed the jest config in react-scripts and default to watch
  mode. `cwd` resolves to the nearest `package.json` so tests run from the
  owning package, not the repo root (whose package.json has no test script).
- **C#**: easy-dotnet's bundled adapter — it reuses the cached solution and
  testrunner state, and `strategy = 'dap'` routes to its netcoredbg debug
  flow. `test_runner.neotest_integration = true` in `lua/debugging.lua`
  disables easy-dotnet's own buffer signs/keymaps so neotest owns them.

Keymaps live under `<leader>t`.

The cargo runner in `lua/test.lua` stays as-is; swap it for `neotest-rust`
only if rust work resumes and the hand-rolled version falls short.

## Alternatives considered

- **Extend the hand-rolled runner to jest/dotnet**: keeps zero plugins, but
  means writing and maintaining output parsers and test-location discovery per
  framework — exactly what neotest adapters already are.
- **easy-dotnet's built-in test runner window alone**: covers C# well but
  nothing else, and results live in a separate window rather than inline.
- **vim-test**: runs tests but has no inline-results story; nvim-dap
  integration and per-test diagnostics would still be manual.
