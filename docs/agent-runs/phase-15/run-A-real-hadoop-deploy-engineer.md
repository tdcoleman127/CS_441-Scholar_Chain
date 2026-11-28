# Phase 15 extension, A-real hadoop stage (real DBLP 10k): deploy-engineer report (condensed)

Assembled by the orchestrator from deploy-engineer's final report, 2026-11-28 (UTC). Account ID redacted.

```text
STATUS: COMPLETE (script exit 0)
Run ID: run:v1:085b7b1fb54dbcef386f081d1e5c55f9f172810d1a7c4099d49d51acbb4773db
Execution: dev-hadoop-89e77b4de751-085b7b1fb54dbcef, 02:18:42Z to 02:33:57Z (15 min 15 s), SUCCEEDED
git_sha = jar_git_sha = 89e77b4de751; default profile; INPUT-SET dblp-real-10k (manifest sha256 badab59a...ae73),
snapshot dblp-2026-10-03-tcs-v1, 6 objects, 4,881,441 bytes.
Cluster j-078176230INHOE019CI0: ready 02:23:01Z (4 min 19 s); TERMINATED (USER_REQUEST) 02:33:19Z, verified.
Steps: dblp-jobs-1-6 76.6 s; source-jobs-2-3-45-7 200.1 s.
Counters vs expectations: dblp-extract 9520 in / 9520 accepted / 0 rejected (expected 9520); team-extract teams
9520, author-papers 28414, oversize 0 (expected), emitted pairs 37436; source-normalize 17 / 11 / 6 (samples);
exact-ids keys 21899, linked 1308; blocking-candidates blocks 15554, CANDIDATES 215511 (estimate 215272, +0.11%),
oversize 0, largest block m|li|j 104 of 500; graph-export 350816. The 2015-2020 window is applied in Spark,
not checkable here.
Managed scaling: CORE requested 2 -> 3 late in step 2; no third node ran before termination.
Blocking-candidates for ResolveMain: .../run=run-v1-085b7b1f...73db/snapshot=dblp-2026-10-03-tcs-v1/
blocking-candidates/candidates/part-r-00000 (104,095,872 B) and part-r-00001 (116,461,544 B).
Record reports/deployments/phase-15/A-real-hadoop-attempt1.record (COMPLETED); evidence
A-real-hadoop-attempt1-evidence/ (6 files plus SHA256SUMS). Exact account grep 0.
Cost (estimated): ~0.73 node-hours, about USD 0.18.
```

## Human ER step on the real candidates (off-cluster, reported by the human)

- ResolveMain (sbt -J-Xmx6g) on the concatenated 215,511 candidates. ER run ID run:v1:80a770994658467e8bc253ce69a7540978d5076dd48e9b53bb7bff6117e7f8e0 = sha256("er|phase15-A-real|<hadoop run>|er-policy-v5").
- Output: `policy=er-policy-v5 candidates=215511 malformed=0 accepted=30500 conflict=1603 rejected=25881 review-queue=500 unresolved=157527` (30500 + 1603 + 25881 + 157527 = 215511).
- Decisions uploaded unmodified to s3://scholarchain-dev-curated-<acct>/bounded-smoke/er/env=dev/hadoop-run=run-v1-085b7b1f...73db/er-run=run-v1-80a77099...f8e0/ (contains _DECISIONS_MANIFEST.json).
