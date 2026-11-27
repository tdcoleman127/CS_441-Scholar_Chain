# Phase 15 review round 10: code-reviewer (D load generator; manifests and results summary)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-27 (UTC).

VERDICT: REQUEST_CHANGES (1 MAJOR, 2 MINOR; all experiment-engineer)

| # | Severity | Where | Finding |
|---|---|---|---|
| 1 | MAJOR | load-tests/query-load.sh:68-69; D-query-load/plan.yaml; results-summary.md:147-152 | The hardcoded question "Who are the coauthors of Ada Sample 0001?" names a researcher absent from LocalFixture (LocalFixture.scala:50-58), so every 2xx is the 200 ABSTAINED unknown-researcher early exit (QueryApiSuite.scala:143-147), not an answered query; Phase 14 smoke switched to "Alice Adams" for this reason; requests.csv does not record answer status, so it would be undetectable later. Fix: use "Alice Adams" and record the answer status per row, or disclose. |
| 2 | MINOR | A-baseline/manifest-hadoop.json:4 | Description says "pre-registered window", false now that the window was filled after the run; a collection run would seal it into run.json. |
| 3 | MINOR | query-load.sh:550, :505, :264-267 | On an interrupted run, throughput uses the planned window and measure_end_utc is the planned end; use min(load end, planned end) or print n/a unless COMPLETED. |

Checked and holding: key written only by printf in a umask-077 subshell and unset before curl, never in markers or outputs; EXIT trap before mktemp, all exit paths clean up; caps and dev-only checks before the first network call; base URL must match the dev ALB pattern; workers stop at the deadline, curl --max-time 20; worst case about 190 s under the 300 s wrapper timeout; Idempotency-Key unique and valid; body equals smoke-test.sh:162; nearest-rank percentiles, [start, end) window, 429/5xx/other separated, error rate and rounding correct; fixture independently re-derived by the reviewer (35/35 lines match); check count 65 matches; wrapper gates compatible once the files are committed; every filled manifest value matches the records; results summary matches the reports; local Spark labelled off-cluster; costs estimated; negative results kept; ownership clean; 12-digit grep 0.

Observed by the reviewer: bash -n. Not observed (fence): --self-test, the live load path.
Risks: header-file mode on Windows relies on the %TEMP% NTFS ACL (same as smoke-test.sh); SIGKILL would leave the header file (unreachable within the timeout); dev is HTTP only (decision D12).
