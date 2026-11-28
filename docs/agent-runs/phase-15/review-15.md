# Phase 15 extension review round 15: code-reviewer (narrow re-check of review-14 findings 1-8)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-27 (UTC).

VERDICT: APPROVE (no findings)

- 1: per-stage configuration matches run-bounded-pipeline.sh (hadoop INPUT_SET=dblp-real-10k, snapshot from the input set :503-506; Spark stages INPUT_SET unset, SNAPSHOT_ID=dblp-2026-10-03-tcs-v1, SPARK_RUNTIME=scala213, SPARK_DIST_URI required :388-390 and matching PG_SPARK_DIST_URI_RE); F1 rerun dataset_snapshot fixed; fill_check forbids relabelling.
- 2: F5, C and live-E rows NOT RUN, citing ext-plan8 PART 0; limitations and plans consistent.
- 3: status 000 gives NOT_OBSERVED and verdict INCOMPLETE (idempotency-probe.sh:219-291).
- 4: --key=auto (f3-<run id>) and --key-from newest sealed F3 run; key-source.txt declared; run-order rule stated.
- 5: recovery budget 198 s; 600 + 198 = 798 <= 900 <= 7200.
- 6: redaction covers the three run-experiment.sh contexts in samples, events and tasks files.
- 7: human-commands.md files persisted and referenced; stop-task targets only the dev API service task, admin profile, single call; all F captures redacted; key never echoed.
- 8: make-plots --check strips CR on both sides.
- Non-blocking notes: A-baseline hadoop block says `export SCHOLARCHAIN_RUN_ID=<generated ...>` (fails closed if pasted; should read "leave unset"); F-failure/human-commands.md:78-79 prints the task ID but does not stop on None (stop-task would then fail with no effect).
- Observed by the reviewer: bash -n on 3 scripts; 12-digit grep clean. Not observed (fence): self-tests, make-plots --check, validate-manifest.
- Orchestrator replay, 2026-11-27: `[idempotency-probe] SELF-TEST RESULT status=PASSED checks=68 failures=0`; `[recovery-probe] SELF-TEST RESULT status=PASSED checks=71 failures=0`; `[make-plots] RESULT status=REPRODUCED`.
