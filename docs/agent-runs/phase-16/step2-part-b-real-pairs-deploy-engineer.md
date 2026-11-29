# Phase 16 step 2: spark-part-b rerun with real-data path pairs: deploy-engineer report (condensed)

Assembled by the orchestrator from deploy-engineer's reports, 2026-11-29 (UTC). Account ID redacted.

```text
Dispatch 1: BLOCKED-ON human, no run, USD 0. Jars and pairs had been uploaded to the CURATED bucket
(curated/artifacts/...), where neither the runner role nor the EMR instance role can read; earlier jars live in the
ARTIFACTS bucket. Cause: the orchestrator's upload instructions named the wrong bucket.
Dispatch 2: BLOCKED-ON human, no run, USD 0. HeadObject 404 for all three keys in the artifacts bucket (the
re-upload had not landed). Human re-ran a self-contained block; own listing 18:22 local: spark jar 10996663 B,
hadoop jar 10723441 B, pairs 3118 B in scholarchain-dev-artifacts-<account>/artifacts/.

Dispatch 3: STATUS COMPLETE (one execution, SUCCEEDED, script exit 0; no retry)
Preflight: HEAD dbaecd3, tree clean, no active cluster; head-object found the 3 objects; jar_git_sha = HEAD.
Run: pipeline run:v1:bebf9533...be836; execution dev-spark-part-b-dbaecd300d6c-bebf9533c02b1248 SUCCEEDED
2026-11-29 00:25:21Z-00:36:54Z; Part B run:v1:743e7897d182134ed5c254db834d0226a678ebb89ef3b592491c331403556177.
Cluster j-07272351KYZFZWZ4EDLT 00:25:22Z-00:36:23Z TERMINATED (USER_REQUEST); list-clusters --active empty.
Step s-003544813LS21AC7CCKT COMPLETED 00:30:20Z-00:33:34Z (194 s).
Inputs: stage spark-part-b, scala213, SPARK_DIST_URI, config c646e9f, Part A run 85b2b088, pairs
artifacts/spark-conf/c24afa66.../real-10k-path-pairs-v1.txt, snapshot dblp-2026-10-03-tcs-v1, STEP_TIMEOUT 3600.
PATHS: found 4 / beyond-depth 1 / disconnected 2 / endpoint-missing 1 / invalid 0 = expected 4/1/2/1 exactly.
pathHops 10, bfsLevels 4; rows paths 8, path-evidence 10, path-inputs 4. (Attempt 2: 0/0/0/4, path-evidence 0.)
Versus attempt 2: identical communities 7233 (largest 74, singletons 815), crossCommunityEdges 7381, lpIterations 7
(converged), kcoreRounds 44, coreness histogram, export row counts (researchers 23150, works 9520, coauthor-edges
36594, edge-supporting-works 37436); invariantStatus=pass (15 invariants, 0 violations). Only stage and shuffle
totals differ (path work added).
Output: .../bounded-smoke/spark/env=dev/part-b/run=run-v1-743e7897...6177/ (83 objects).
Alarms: none in ALARM after the run.
Evidence: reports/deployments/phase-16/P16-spark-part-b-real-pairs.record and -evidence/ (6 files + SHA256SUMS);
exact account grep 0.
Cost (est.): NormalizedInstanceHours 24, about USD 0.12.
Open: NAT and Container Insights still on (turn off now per the phase-15 NAT decision); misplaced copies under
curated/artifacts/ remain (human cleanup decision).
```
