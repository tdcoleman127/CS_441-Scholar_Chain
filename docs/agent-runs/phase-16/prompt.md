Phase 16 work order: evaluate data quality, retrieval, answers, and the agentic factory.
Deadline: 2026-11-28 (no later). Runtime stays in fixture mode. Budget: at most USD 3 extra (estimated <= 1).

Step 0 (carried over from Phase 15, before any evaluation that uses the real graph):
- spark-engineer builds a real-data shortest-path pairs file from the dblp-real-10k part-a output (mix of connected,
  disconnected and beyond-depth pairs; version it; record how pairs were chosen).
- deploy-engineer reruns spark-part-b on EMR with the ce6209f jars and the new pairs (one run, about USD 0.12).
- Then infra-engineer plans NAT off + Container Insights off + the review-16 comment fix; the human approves, applies, commits.

Evaluation suite (experiment-engineer runs it; raw outputs frozen and checksummed before any conclusion is written):
1. Entity resolution: precision, recall, F1, confusion matrix, coverage, unresolved rate, metrics by matching path,
   on the versioned gold set (sample and real-data ER runs; ambiguous labels go to the human).
2. Graph correctness on the EMR real-data Spark output: referential integrity, duplicate, orphan and edge-support rates;
   known small-graph degree/component/path/community/bridge/k-core tests; sampled provenance audit.
3. Retrieval (offline, fixture data): Recall@K, Precision@K where labels allow, MRR, nDCG where graded labels exist,
   for graph-only, vector-only and fused retrieval. Covers experiment E offline; OpenSearch not run.
4. Answer quality: claim support rate; coauthor-edge, path and supporting-publication validity; identifier and number
   accuracy; contradiction rate; abstention quality; human rating rubric for usefulness and clarity (the human rates).
5. Performance and elasticity: tables from the frozen Phase 15 raw results (throughput, p50/p95/p99, errors,
   scaling delay, recovery time, estimated cost). No new load runs unless approved.
6. Agentic factory: first-pass acceptance by agent, BLOCKED-ON events, ownership violations caught, reviewer findings
   by severity, repair iterations per phase, manual interventions, hooks/tests that prevented unsafe actions, artifacts
   needing substantial human rewrite. Source: docs/agent-runs/** and git history.
7. Reproducibility: clean-checkout sbt check, bounded pipeline replay evidence, deployment from approved plan,
   regeneration of every reported table and plot.

Gates: benchmark questions and relevance labels are versioned and reviewed independently of the prompt that produces
the answers (test-engineer or code-reviewer review). documentation-engineer writes docs/evaluation.md only after
the raw outputs are frozen, separating measured facts from interpretation, with confidence intervals or variability
where repeats are feasible, threats to validity, and missing data. Negative results stay. code-reviewer gives a final
APPROVE before the human closes the phase.