# Phase 15 extension, A-real spark-part-b attempt 2 and B-real attempt 2: deploy-engineer report (condensed)

Assembled by the orchestrator from deploy-engineer's final report, 2026-11-28 (UTC). Account ID redacted.

```text
STATUS: COMPLETE (both runs COMPLETED, script exit 0)
Preconditions: HEAD 9f174de, tree clean; diff ce6209f..HEAD = human-gate.md + review-16.md only; review-16 APPROVE;
"repair 6 accepted" gate line present; plan 8 applied; no active cluster. Jars ce6209f.

RUN 1: A-real spark-part-b attempt 2 - COMPLETED
Run ID run:v1:a952896ae1030804aaf2256c0096807ec2f7adf5335253632a1a872985031f99;
execution dev-spark-part-b-9f174de886cf-a952896ae1030804 SUCCEEDED; step_timeout_seconds=3600 (inline, per review 16).
Cluster j-01972152CP6F32ATNH3O 07:48:52Z-07:58:36Z, TERMINATED (USER_REQUEST); NormalizedInstanceHours 24.
Step s-06081883AEP6YNGHHUU4 COMPLETED 07:53:57-07:56:49 (172 s).
Output .../spark/env=dev/part-b/run=run-v1-5d75852ee50bf9b4ecf066ebf5a271e5d10a3ad938ba51c8f140d5b4fc0f239e
(77 objects; partA=run:v1:85b2b088...47aa).
Counts: communities 7233 (largest 74, singletons 815), crossCommunityEdges 7381, lpIterationsRun 7, lpConverged 1;
kcoreRounds 44 (explains the attempt-1 failure at cap 20); max coreness 12
(0=795 1=4360 2=6416 3=5495 4=3413 5=1540 6=613 7=270 8=130 9=44 10=49 11=12 12=13);
paths found 0, disconnected 0, beyond-depth 0, endpoint-missing 4 (path-evidence 0);
export rows researchers/metrics/components/community-membership 23150 each, works 9520, coauthor-edges 36594,
edge-supporting-works 37436, communities 7233. invariantStatus=pass (15 invariants, all 0 violations).
FINDING: all 4 benchmark path pairs are endpoint-missing - the pairs file (artifacts/spark-conf/c646e9f.../)
names sample-data researchers absent from the real graph. Needs real-data pairs (owner: spark-engineer or
experiment-engineer). Cost (est.): ~0.49 node-hours, ~USD 0.12.

RUN 2: B-real attempt 2 (burst, dblp-real-10k) - COMPLETED
Run ID run:v1:ee3721ae3562e68fefdf79648a3cd7df3f86f686faab58f781ed5f41dfe1515e;
execution dev-hadoop-9f174de886cf-ee3721ae3562e68f SUCCEEDED.
Cluster j-0613572857OBPITBTXP 08:02:55Z as reported (raw emr-describe-cluster-final.json: 08:02:45Z; review 17
finding 4)-08:48:32Z, TERMINATED (USER_REQUEST); NormalizedInstanceHours 32.
Steps [A-real default profile]: dblp-jobs-1-6 250.5 s as reported (raw list-steps: 252.5 s; correction by
experiment-engineer, see ext-record-real-results-experiment-engineer.md) [76.6 s]; source-jobs-2-3-45-7 840.1 s [200.1 s];
burst-cooldown 602.1 s.
Counters identical to A-real for all 6 jobs (INPUT/ACCEPTED 9520, AUTHOR_PAPERS 28414, EMITTED_PAIR 37436,
CANDIDATES 215511, EXPORTED 350816, largest block 104/500). 354 output objects.
Attempt-1 job 5 AM kill (exit 154) NOT reproduced: job 5 ok=true through the same 3/2/3 resize churn.
Timeline (UTC, CORE requested/running): 08:10:20 3/2 RESIZING; 08:12:18 2/2; 08:14:18 2/3 (4th node created
08:10:44, ready 08:12:49); 08:16:43-08:26:42 3/3 RUNNING; 08:30:07 2/3 RESIZING; 08:32:21 and 08:34:20 2/2 RUNNING
(node removed 08:30:26); 08:47:30 all nodes ended.
ContainerPending max (5-min buckets): 08:05=21, 08:10=70, 08:15=70, 08:20=378, 08:25=109, 08:30 onward=0.
Verdict: SCALE-OUT observed (third core ready 08:12:49Z); SCALE-IN observed (requested by 08:30:07 after step 2
ended 08:26:55; node removed 08:30:26Z), before the cooldown step. Cost (est.): ~2.56 node-hours, ~USD 0.61.

Evidence (redacted, SHA256SUMS, exact account grep 0):
reports/deployments/phase-15/A-real-spark-part-b-attempt2-evidence/ + A-real-spark-part-b-attempt2.record
reports/deployments/phase-15/B-hadoop-burst-real-attempt2-evidence/ + B-hadoop-burst-real-attempt2.record
Termination: both clusters TERMINATED, verified; list-clusters --active empty.
Note (self-reported): three read-only termination waits ran in parallel instead of sequentially; no AWS effect.
Risks: NAT gateway still on; partial curated dirs from part-b attempt 1 and B-real attempt 1 remain (Phase 17).
Manual action: commit evidence; NAT off; real-data path pairs; cleanup decision for partial dirs.
COMMIT 9f174de (jars ce6209f) | PLAN 9285279a... | us-east-1 / dev | COST TOTAL ~USD 0.73 (estimated).
```
