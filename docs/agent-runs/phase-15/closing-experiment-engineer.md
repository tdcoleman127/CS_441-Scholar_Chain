# Phase 15 closing: experiment-engineer (D load generator; manifests filled from evidence)

Assembled by the orchestrator from experiment-engineer's final report, 2026-11-27 (UTC). No commit, no load, no AWS calls by the agent.

```text
STATUS: COMPLETE (D pending a human run)
Part 1, load generator:
  load-tests/query-load.sh (bash, curl, date; caps: clients <= 10 built-in and <= max_concurrency;
  warm-up + duration <= max duration; env dev only; API key read at run time into a mode-600 header file).
  Offline self-test on load-tests/fixtures/query-load-selftest/ (25-row fixture, hand-computed
  summary.expected): 65/65 PASS; 4 mutants on scratchpad copies all caught (floor rank, warm-up
  inclusion, 429 as other 4xx, inclusive window end). bash -n OK. Cap refusals exit 2 offline.
  --summarize output byte-identical to summary.expected. Live load path NOT run.
  Wrapper: scripts/run-experiment.sh still applies (manifest and script must be tracked; clean tree,
  untracked experiments/results/ allowed; readonly SSO; no static AWS keys in env). Human runs D outside
  Claude because the guard blocks agents from referencing the smoke key.
  Correction: Secrets Manager scholarchain/dev/api-key-digests holds SHA-256 digests, not keys; the human
  enters the plaintext key with read -rs.
Part 2, manifests (FILL replaced only with observed values, after the runs; orchestrator decision):
  A hadoop: run:v1:88e830d7...5309, window 19:08:37Z-19:40:30Z (record +/- 10 min).
  F1: run:v1:cac5ccfa...9f2c, 20:29:11Z-21:02:06Z.
  B: run:v1:a538d9cc...5987, 20:59:13Z-21:59:47Z.
  Spark part-a and part-b manifests: NOT-RUN-ON-EMR (parser refuses them); local-mode run IDs kept in
  local-spark-results.md, not in EMR manifests.
  plan.yaml: run commit SHAs per run; E9 and NAT window entries; S5 marked WRITTEN.
  experiments/phase-15/results-summary.md: each experiment, status, evidence path; failed runs with causes;
  not run: F0, F2, B0, C, E, E9. Estimated cost: A 0.45, F 0.09, B 0.52, NAT 1.30; total about 2.35 of 8.00.
Deviation noted: NAT was on during A attempts 2-5 (A plan assumed off); A5 is an informal comparison for B.
```
