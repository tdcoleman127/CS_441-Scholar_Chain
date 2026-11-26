# Phase 15, Experiment F1 (spark-part-a, invalid config): deploy-engineer report (condensed)

Assembled by the orchestrator from deploy-engineer's final report, 2026-11-26 (UTC). Account ID redacted. Negative result kept (CLAUDE.md law 7).

```text
STATUS: BLOCKED-ON (F1 ran and failed safely, for an unexpected cause; A part-a and part-b not run)
Run ID: run:v1:cac5ccfa357fc5dbd9d1117d213bf4518357195dc77624c749d11a5c76cb9f2c
Execution: dev-spark-part-a-0e9c79a117a5-cac5ccfa357fc5db, 20:39:28Z to 20:48:27Z, FAILED (PipelineStepFailed); exit 4
git_sha 0e9c79a117a5 (HEAD); jar_git_sha 793b7eb5ebd9 (allowed ancestor); inputs: attempt-5 hadoop output,
ER decisions run:v1:35c93a61...00ce, F1 config artifacts/experiments/phase-15/f1/invalid-config-missing-graph-keys.conf.
Cluster j-01926183HMDU2DTC875X: ready 20:43:45Z (4 min 17 s), 1 primary + 2 core; TERMINATED (USER_REQUEST)
20:47:21Z, verified by the script and independently.
Step s-044527619YVDVULEUS0B FAILED after 30.6 s ("Unknown Error.", exitCode 1). Decisive stderr:
  java.lang.NoSuchMethodError: 'java.lang.Object scala.Predef$.refArrayOps(java.lang.Object[])'
  at edu.uic.cs441.scholarchain.spark.PartAMain$.main(PartA.scala:1220)   (argument parsing, before config load)
Cause: Scala binary incompatibility. EMR 7.14 Spark 3.5 is built for Scala 2.12.18; the sparkAnalytics module is
Scala 3.3 and needs the Scala 2.13 standard library. Documented in build.sbt lines 13-17 and escalated in the
phase-02 report.
Safe failure: PASS (step FAILED; 0 objects under bounded-smoke/spark/; cluster TERMINATED; record written).
Intended F1 cause (ConfigLoader rejects missing graph.* keys): NOT OBSERVED.
A part-a and part-b: NOT RUN (same jar, same main; would fail at PartA.scala:1220 regardless of config).
Record reports/deployments/phase-15/F1-spark-invalid-config.record (status=FAILED); evidence
reports/deployments/phase-15/F1-spark-invalid-config-evidence/ (10 files plus SHA256SUMS). Exact account grep: 0.
Alarm scholarchain-dev-pipeline-failed in ALARM from 20:49:45Z (expected). Cost about USD 0.09 (estimated).
```

## Orchestrator notes

- Every Spark stage on EMR 7.x is blocked by the Scala 2.12 runtime; the fix is a build or platform decision for the human (build-engineer, spark-engineer, possibly infra-engineer).
- The hadoop stage and Experiment B's hadoop burst path do not use the Spark jar and are unaffected.
