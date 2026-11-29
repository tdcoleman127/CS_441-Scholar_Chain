# Phase 17 final gate: `sbt clean check` from a clean checkout (human run)

Recorded by the orchestrator, 2026-11-29 (UTC), from the human's run and the orchestrator's read-only inspection of
the log. test-engineer's official test report follows after the usage-limit reset (2026-11-30 12:00 America/Chicago).

- Clone: `git clone` of the working repository into `$HOME/scholarchain-clean` (outside the repository).
  Clone HEAD: `ca15304` ("Phase 17: final report (pass B; ...)").
- Command (human, Git Bash): `sbt -batch clean check 2>&1 | tee "$HOME/scholarchain-clean-check.log"`.
- Result: `[success] Total time: 492 s (0:08:12.0), completed Nov 29, 2026, 4:01:27 AM` (local time).
- Test lines (8 test runs, all `Failed 0, Errors 0`):
  - Passed: Total 73, Failed 0, Errors 0, Passed 71, Skipped 2
  - Passed: Total 160, Failed 0, Errors 0, Passed 160
  - Passed: Total 70, Failed 0, Errors 0, Passed 70
  - Passed: Total 93, Failed 0, Errors 0, Passed 93
  - Passed: Total 63, Failed 0, Errors 0, Passed 63
  - Passed: Total 191, Failed 0, Errors 0, Passed 191
  - Passed: Total 83, Failed 0, Errors 0, Passed 83
  - Passed: Total 60, Failed 0, Errors 0, Passed 60
  - Sum: 793 tests, 791 passed, 2 skipped, 0 failed, 0 errors (matches the Phase 16/17 working-tree runs).
- `[error]` lines in the log: 0. `markTestRun: updated C:\Users\figge\scholarchain-clean\.claude\.last-test-run`
  (log line 212499; the clone's marker, not this repository's).
- Log: `$HOME/scholarchain-clean-check.log` (212,000+ lines, not copied into the repository),
  sha256 99a2582f105947f304d91a50483c2cbe22d3688203706cfea4eb9cb065fa78dc.
