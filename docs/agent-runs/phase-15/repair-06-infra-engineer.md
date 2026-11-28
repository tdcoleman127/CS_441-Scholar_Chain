# Phase 15 repair 6: infra-engineer (k-core round bound for real-data Part B)

Assembled by the orchestrator from infra-engineer's final report, 2026-11-28 (UTC).

```text
STATUS: COMPLETE
Cause: A-real spark-part-b failed with "k-core peeling did not finish within 20 rounds" (KCore.run,
GraphAlgorithms.scala:105). KCore spends one round per removal wave plus one per k jump (each distinct coreness
value), so it needs at least 2 rounds per distinct coreness value plus cascade depth; coreness <= max degree
(163 on dblp-real-10k). Hard worst case |V| + max coreness + 1.
Fix: scripts/run-bounded-pipeline.sh SPARK_KCORE_MAX_ROUNDS 20 -> 200 (one constant; default and burst profiles);
comment with the reasoning. pipeline-gates.sh has no k-core cap (unchanged). check.sh gate 3b: two assertions
(bounded value 200; passed as --kcore-max-rounds).
Run ID: PartB.configFingerprint hashes kcoreMaxRounds (PartB.scala:94-107), so attempt 2 gets a new run ID and
does not collide with the partial attempt-1 directory run=run-v1-75e02c42...; --attempt not needed.
Tests: bash -n OK; check.sh --skip-sbt status=INCOMPLETE failed=none (gates 0-7, 9 OK; 3b PG-RESULT pass=92
fail=0; terraform test 34/0; sbt skipped).
Cost: about 5-15 s per extra round (estimate); unused rounds cost nothing; the 3600 s step timeout is the backstop.
Risk: more than ~100 distinct coreness values or long cascades would exceed 200 again.
Review: narrow script-constant change; verified by the orchestrator from the diff (constant and comment only in
run-bounded-pipeline.sh, 3 lines in check.sh) and the owner's observed check.sh output; no separate reviewer round
(usage budget).
```
