# Phase 15 extension: real-data results recorded, plots refreshed: experiment-engineer report (condensed)

Assembled by the orchestrator from experiment-engineer's final report, 2026-11-28 (UTC). Offline work from committed
evidence at HEAD 8894934; no AWS calls, no run-experiment.sh, no commit.

```text
STATUS: COMPLETE (36 paths changed, all under experiments/; load-tests/ unchanged)
Created: A-baseline/manifest-spark-part-b-real-attempt2.json, B-burst/manifest-hadoop-burst-real-attempt2.json;
plots b-timeline-real-attempt2, b-timeline-real-attempt1-failed, steps-a-real-vs-b-real (.svg/.tsv/.caption.txt)
plus plots/caveats/*.txt for each.
Modified: manifests hadoop-real, spark-part-a-real, spark-part-b-real (attempt 1), hadoop-burst-real (attempt 1),
f1-rerun-scala213; plan.yaml and the A/B/D/F plan.yaml files; results-summary.md (limitations 1-23, 17-23 new);
tools/derive_plots.py; plots/inputs.tsv; 3 sample plots and the D plot regenerated (D now includes c3).
Unchanged: D c3, F3, F3b, F4 manifests (byte-identical to their sealed copies).

Validation (observed by the agent):
- validate-manifest.sh status=VALID exit=0 for all 7 changed/new manifests (2 attempt-2 manifests with
  allow-untracked until committed)
- make-plots.sh --check: NOT-REPRODUCED differences=3 before regeneration (D lacked c3);
  after: [make-plots] RESULT status=REPRODUCED (18/18 SAME)
- sha256sum -c OK for 7 real-data evidence dirs and 8 sealed runs; --summarize | cmp reproduced D c3, F3, F3b#2, F4
- account-ID grep over the 36 changed files: 0 hits
- [query-load] SELF-TEST RESULT status=PASSED checks=101 failures=0
- [idempotency-probe] SELF-TEST RESULT status=PASSED checks=68 failures=0
- [recovery-probe] SELF-TEST RESULT status=PASSED checks=71 failures=0

Key results: hadoop 9520 works, 215511 candidates; ER accepted 30500 / conflict 1603 / rejected 25881 /
unresolved 157527; part-a 23150 researchers, 36594 edges, 5209 components; part-b k-core 44 rounds (max coreness 12),
4/4 path pairs endpoint-missing. Steps A-real 76.6/200.1 s; B-real attempt 2 252.5/840.1/602.1 s.
B-real attempt 2: core 2->3 (node ready 08:12:49Z), 3->2 (removed 08:30:26Z), both before cooldown (08:31:59Z);
ContainerPending max 21/70/70/378/109 (08:05-08:25), 0 from 08:30. Attempt 1 scaled out, then job-5 AM exit 154
(04:14:37Z); not recurring in attempt 2.
Failed runs kept: part-b attempt 1, F1 rerun, B-real attempt 1, F3b attempt 1.

Corrections and caveats reported by the agent:
1. B-real attempt 2 step 1 is 252.5 s (raw list-steps); the orchestrator's 250.5 s was attempt 1's value.
   The orchestrator's run report run-A-real-partb-B-real-attempt2-deploy-engineer.md quotes deploy-engineer's 250.5 s.
2. Its earlier "launched-task counters not captured" claim was wrong; counters are in the pipeline stdout logs.
3. Node-ready/removal times 08:12:49Z and 08:30:26Z come from deploy-engineer's report, not committed raw files.
4. F1 rerun was rejected for a missing schema version; rejection of missing graph.* keys stays NOT_OBSERVED.
5. No separate run reports exist for part-a, part-b attempt 1, F1 rerun, B-real attempt 1, or the human runs.
6. No YAML parser available; plan files checked by inspection only.
Cost: agent's itemized estimate from evidence ~USD 2.7 as of 20:57Z (EMR ~1.54, NAT <= 1.17); the orchestrator's
running figure was ~USD 4.0. Both are estimates; the difference is not itemized in evidence. Either is within USD 12.
Next gate: code-reviewer. Phase 16: real-data path-pairs file (spark-engineer), then a part-b rerun (~USD 0.12)
under a new approved manifest. Phase 17: cleanup of partial dirs run-v1-75e02c42, run-v1-6646ad4e.
```
