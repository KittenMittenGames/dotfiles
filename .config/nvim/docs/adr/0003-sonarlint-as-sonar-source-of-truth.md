# 0003 — SonarLint is the single source for Sonar rules

Date: 2026-09-10
Status: Accepted

## Context

MAISA's quality gate runs on SonarCloud. In the editor the same rules arrive
from up to three places: the SonarLint language server (connected to the org's
quality profile), Roslyn running the `SonarAnalyzer.CSharp` NuGet package that
START pulls in via `Directory.Build.props`, and eslint. The result was every
C# Sonar issue shown twice (`S1481` and `csharpsquid:S1481`), every issue at
WARN regardless of impact, and no way to tell what the gate will actually
block: only issues on *new code* count.

## Decision

`custom/plugins/sonarlint.lua` owns how Sonar rules appear:

- **Severity comes from Sonar, not the server's flat WARN.** Impact HIGH and
  BLOCKER map to WARN, MEDIUM to INFO, LOW and INFO to HINT. Anything the
  server flags as *not* on new code drops to HINT regardless of impact, so
  legacy findings stay discoverable but never nag.
- **Roslyn's copies are hidden while SonarLint is attached** (pull-diagnostic
  items whose code matches `S\d+`). SonarLint's copy is kept because it carries
  the org profile, the new-code flag, and `hasQuickFix`. Roslyn's own IDE/CA
  rules are untouched.
- **Sonar diagnostics are visually distinct**: sign and virtual-text prefix `S`
  on their namespace.
- **Review workflow as commands**, not keymaps: `:SonarBranch` loads every
  C#/TS/JS file changed against `origin/HEAD`, waits for the server to publish,
  and fills quickfix with new-code issues (`!` includes old code, `[fix]` marks
  fixable ones). `:SonarFix` applies SonarLint quick fixes that are the only
  fix offered for a diagnostic, bottom-up; `!` runs it over the last scan.
  Ambiguous fixes are listed for a manual pick. Buffers are left unsaved.

- **Open-source C# analyzer only.** Mason ships Sonar's commercial
  `csharpenterprise.jar` too, and in connected mode the server switches to it
  whenever the org's plan allows. The server refuses to set up C# unless both
  analyzer paths are given, so both point at `sonarcsharp.jar`; the commercial
  rules simply never run locally. Findings that only the enterprise analyzer
  produces will still appear on SonarCloud.

Globally, virtual text now shows WARN and above only; INFO/HINT keep signs and
the cursor-line virtual lines.

## Alternatives considered

- **Hide SonarLint's C# copy and keep Roslyn's**: Roslyn's has resolvable code
  fixes, but no new-code flag and no org profile, and it does not cover TS.
- **Query the SonarCloud PR API instead of local analysis**: exact gate result,
  but only once a PR exists and without quick fixes. Still useful alongside
  `:SonarBranch`; START's Claude settings already carry the curl for it.
- **Turn off `SonarAnalyzer.CSharp` in the repo**: not this repo's call.
