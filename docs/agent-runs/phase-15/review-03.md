# Phase 15 review round 3: code-reviewer (spark-engineer diff and experiment-engineer design files)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-25.

VERDICT: REQUEST_CHANGES, from Scope B only. Scope A (spark-engineer) has no findings and is approved on its own.

Scope A (modules/spark/**), verified with no findings:
- PartB.parsePathPairs (PartB.scala:86-92) is the old inline parsing moved unchanged; PartBMain:904 calls it; CRLF and malformed-line skipping preserved (test 6).
- bounded-dev.conf:20-40 has exactly the approved values (window 2015-2025 for bounded EMR runs only; runtime stays 2015-2020); no account, bucket, endpoint, or secret.
- Pair IDs and the 285-edge count check out against dblp-sample.xml (C(24,2) = 276 + 3 + 6); tests pin the conf values, the pair list, and both ER variants.
- EMR read access: the EMR instance role and the pipeline-runner preflight can read only <artifacts bucket>/artifacts/*. Upload the Spark files to s3://<artifacts bucket>/artifacts/spark-conf/<git sha>/ (a spark-conf/ prefix outside artifacts/ would fail the preflight with exit 3).
- Ownership clean.
- Reviewer ran sbt sparkAnalytics/testOnly BoundedDevConfigSuite: 10 passed, 0 failed.

Scope B (experiments/phase-15/**) findings:

| # | Severity | Where | Finding | Owner |
|---|---|---|---|---|
| F-1 | MAJOR | B-burst/plan.yaml:37-42 | the burst run block sets SNAPSHOT_ID but not SCHOLARCHAIN_PIPELINE_PROFILE=burst or an INPUT_SET: the run would use default sizes on sample-v1 inputs while labelled with a larger snapshot ID (provenance mislabel; no scaling) | experiment-engineer |
| F-2 | MAJOR | F-failure/plan.yaml:24, 47, 51 | the invalid conf is uploaded outside artifacts/; the preflight head-object is denied (exit 3) before any execution, so F1 never produces a failed step or alarm. Use artifacts/experiments/phase-15/f1/ | experiment-engineer |
| F-3 | MINOR | plan.yaml, A-baseline/plan.yaml, B-burst/plan.yaml, F-failure/plan.yaml | stale text: approval not recorded, core max FILL, no burst sizes, S1 constraints, ER "BLOCKED", generic conf name, fixed record paths (reruns need a new path), spark-part-b block missing SPARK_JAR_URI and SPARK_CONFIG_URI | experiment-engineer |
| F-4 | MINOR | A-baseline/manifest-*.json:10, D-query-load/manifest-c*.json:11 | each manifest records the whole experiment bound (A 2.00 x3, D 0.50 x3); records should show a per-run share or a note so they match the gate | experiment-engineer |

Validation: 11 experiment JSON files parse; no account ID, ARN, bucket name, or secret in experiments/phase-15.
Risk: the S3 copy of bounded-dev.conf is linked to the commit only by the <git sha> in its key.
