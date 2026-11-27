# Phase 15 extension Track 1: experiment-engineer (condensed)

Assembled by the orchestrator from experiment-engineer's final report, 2026-11-27 (UTC). Offline only; no commit; raw data unchanged (c10 and B checksums re-verified OK).

```text
STATUS: COMPLETE
Plots: experiments/phase-15/tools/{derive_plots.py, make-plots.sh} (Python stdlib, hand-written deterministic SVG);
plots/b-timeline-sample-attempt1, d-query-load, steps-a5-vs-b-sample (.svg, .tsv, .caption.txt) plus caveats;
make-plots.sh --check REPRODUCED 9/9 (tamper test NOT-REPRODUCED, then REPRODUCED).
Gap: launched map/reduce counts are in no evidence; the steps plot shows a lower bound from the S3 output listing.
Limitations: results-summary.md section "Limitations", items 1-16.
D c3: D-query-load/manifest-c3.json (clients 3, 30 s warm-up + 120 s), ECS task-count capture before and after.
F: load-tests/idempotency-probe.sh (self-test 49/49) and recovery-probe.sh (self-test 65/65); manifests
f-idempotency, f-recovery-task-stop (human stop-task on the API task; observer polls /healthz, cap 600 s),
f-idempotency-after-restart; metrics/recovery.json. Code-predicted F3: replay 200 with Idempotent-Replayed,
same key + different body 409 IDEMPOTENCY_CONFLICT (Router.scala:100-113, QueryService.scala:139-159);
F3b: key store is in-memory per task, so fresh after restart (Records.scala:103-107). F5 retry/DLQ: placeholder.
Manifests filled after the run (template-valid): A-real hadoop, spark-part-a, spark-part-b; B-real burst;
F1 rerun (scala213). Validator experiments/phase-15/tools/validate-manifest.sh uses run-experiment.sh's own parser.
Proposed cost shares (within the USD 12 extension bound, not approved): A-real 0.80 per stage, B-real 1.50,
F1 rerun 0.40, D c3 0.17, F3/F3b/F4 0.05 each; total about 4.62.
Prerequisite: run-experiment.sh refuses untracked manifests and a dirty tree; the real input set must be committed.
```
