# Phase 15, Step 1: experiment-engineer design report (condensed)

Assembled by the orchestrator from experiment-engineer's final report, 2026-11-24. No AWS calls, no runs, no commit.

```text
STATUS: BLOCKED-ON (design written; scripts cannot yet drive B, and A's Spark stages need ER output)
OWNER: experiment-engineer

FILES CREATED (experiments/phase-15/): plan.yaml (approval status, dataset snapshot sample-manifest-v1
with SHA256SUMS hash, fixed configuration, run-ID sources, raw paths, timestamp sync, cost, run order,
blockers S1-S5); A-baseline/ (plan.yaml, manifest-hadoop.json, manifest-spark-part-a.json,
manifest-spark-part-b.json); B-burst/ (plan.yaml, manifest-hadoop-burst.json); F-failure/ (plan.yaml,
manifest-f1-step-failure.json, invalid-config-missing-graph-keys.conf); D-query-load/ (plan.yaml,
manifest-c1/c5/c10.json); C-not-run.yaml; E-not-run.yaml; metrics/ (emr-pipeline.json,
states-pipeline.json, query-load.json, CloudWatch SEARCH expressions, no account or cluster IDs).
Manifests carry FILL placeholders (run IDs, metric windows) and are deliberately not runnable yet.

run-experiment.sh as read: one git-tracked flat JSON manifest (scholarchain-experiment/v1, unknown keys
refused); clean tree except experiments/results/; command none, smoke-test.sh, or load-tests/<name>.sh;
cloud calls only sts get-caller-identity and cloudwatch get-metric-data (read-only profile); ask
prompt; writes experiments/results/<id>/<run-id>/ read-only.

Blockers:
- S1: run-bounded-pipeline.sh clean-tree check and HEAD-SHA jar key force a commit and jar re-upload
  between every execution.
- S2: no configuration lever for B (hard-coded 29,249-byte inputs, fixed reducers and partitions,
  one execution at a time, managed-scaling minimum includes the primary node).
- S3: no mapped script produces the ER decisions directory (ResolveMain is off-cluster, human-run).
- S4: run-experiment.sh collects only get-metric-data (no alarm history, instance-group events, step
  timings); interim: read-only CLI output saved once into <exp>/raw-supplement/.
- F redesigned: an invalid input path is caught by preflight (exit 3, no step failure); F1 uses an
  invalid Spark config so PartAMain exits 2 before creating a SparkSession.
- D needs load-tests/query-load.sh (not written; about 150-200 lines specified in D plan.yaml); at
  5 and 10 clients it mostly measures the per-principal rate limit (2 req/s, burst 10).

Risk raised: experiments/phase-16/offline/raw/04-er-gold-eval-v5.txt (committed in 5c00b8a) was
overwritten by a later re-run (only the final sbt timing line differs; metric lines identical). Human
decision.

Cost bounds proposed (estimated): A USD 2.00, F 1.50, D 0.50, B 3.00 (B0 null control 0.60); total
about USD 8 against the USD 25 budget.
```
