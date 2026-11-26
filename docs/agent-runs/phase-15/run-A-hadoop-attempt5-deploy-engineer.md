# Phase 15, Experiment A hadoop stage, attempt 5 (final, human option A): deploy-engineer report (condensed)

Assembled by the orchestrator from deploy-engineer's final report, 2026-11-26 (UTC). Account ID redacted.

```text
STATUS: COMPLETE (script exit 0, RESULT status=COMPLETED)
Run ID: run:v1:88e830d78b4e0ed8f276a8e0af6554a0efe2a1f81a28c4f861367c74b6525309
Execution: dev-hadoop-793b7eb5ebd9-88e830d78b4e0ed8, 19:18:56.219Z to 19:29:59.735Z (11 min 4 s), SUCCEEDED
git_sha = jar_git_sha = 793b7eb5ebd9a418891c49b56ac63cf7120db895; profile default (reducers 2, export 2,
shuffle 4, cooldown 0); input set sample-v1; snapshot sample-manifest-v1; three values inline in the command.
Preflight: emr-primary and emr-core carry the all-traffic egress rules live (plan 5).
Cluster j-0263614EVHW7GTMVSA8 (emr-7.14.0): created 19:18:56Z; WAITING 19:23:44Z (4 min 48 s overhead);
1 primary + 2 core RUNNING; TERMINATING ~19:27:46Z; TERMINATED (USER_REQUEST, state machine) 19:29:41Z.
Steps: s-09359441EIBN42Z882PD dblp-jobs-1-6 COMPLETED 62.6 s; s-0805654273RG4OBYTN9N
source-jobs-2-3-45-7 COMPLETED 168.1 s; total 230.7 s.
Counters (all ok=true):
  dblp-extract in 13, accepted 7, rejects 6 (SCHEMA_FAILURE 2, UNSUPPORTED_TYPE 3, MISSING_KEY 1)
  team-extract in 7, teams 7, author-papers 35, emitted pairs 285, oversize 0
  source-normalize in 17, accepted 11, rejects 6, header skipped 1, citations 4
  exact-ids in 18, keys 20, linked 5, duplicate 8, missing 4
  blocking-candidates in 18, blocks 17, candidates 968, oversize 0 (largest block 42 of cap 500)
  graph-export in 1459, exported 1459
Output: 65 objects under s3://scholarchain-dev-curated-<acct>/bounded-smoke/hadoop/env=dev/
run=run-v1-88e830d7...5309/snapshot=sample-manifest-v1/{dblp-extract, team-extract, source-normalize,
exact-ids, blocking-candidates, graph-export}; blocking-candidates/candidates/part-r-00000 and -00001.
Managed scaling: did not act (core stayed 2; ~29 KB input). EMR created no SGs or endpoints. Alarms: none.
Termination verified independently. Exact account grep: 0.
Record reports/deployments/phase-15/A-hadoop-attempt5.record (status=COMPLETED); evidence
reports/deployments/phase-15/A-hadoop-attempt5-evidence/ (16 files plus SHA256SUMS).
Cost (estimated): ~0.54 node-hours, about USD 0.13; NormalizedInstanceHours 24; Phase 15 A total about
USD 0.45 of 2.00.
Next: human runs ResolveMain off-cluster on the 968 candidates and uploads the decisions directory
(_DECISIONS_MANIFEST.json, er-outputs-v2 layout, unmodified); then spark-part-a (F1 first), spark-part-b.
```

## Orchestrator notes

- Five attempts in total; attempts 1-4 failed on four distinct infrastructure causes (Step Functions AddTags grant; EMR cleanup service-linked role; AmazonEMRServicePolicy_v2 request tag; EMR node security groups without egress). Each repair held; attempt 5 is the first EMR job execution of the project.
- Manifests still hold FILL values; experiment-engineer fills run IDs and windows after the runs.
