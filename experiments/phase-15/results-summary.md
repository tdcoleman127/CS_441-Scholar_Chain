# Phase 15 experiment results summary

Owner: experiment-engineer. Written 2026-11-26 and updated 2026-11-27 (D results, derived plots, extension manifests, consolidated Limitations section at the end) from the committed run reports and deployment records; no value below was measured by experiment-engineer itself. All times UTC. All costs are ESTIMATES (not checked against billing). Account IDs are omitted.

**Run IDs were filled AFTER the runs (orchestrator decision).** The design called for pre-registered run IDs. Instead run-bounded-pipeline.sh generated them (docs/agent-runs/phase-15/run-A-hadoop-attempt1-deploy-engineer.md, try 1). The `pipeline_run_id` and metrics window in each manifest were copied from the deploy-engineer record after the run. Window rule: record `started_utc` minus 10 min to record `ended_utc` plus 10 min.

**Collection status.** No `scripts/run-experiment.sh` collection run was made for A, F, or B (there is no `experiments/results/` directory). The raw evidence is deploy-engineer's read-only captures under `reports/deployments/phase-15/` (each directory has a `SHA256SUMS`). The filled A-hadoop, F1, and B manifests now pass the run-experiment.sh parser, so a later read-only metrics collection is possible while CloudWatch keeps the data (1-minute data for 15 days, 5-minute data for 63 days).

## Status table

| Exp | Status | Run ID | Window (record start to end) | Evidence | Est. cost USD |
|---|---|---|---|---|---|
| A hadoop | COMPLETED (attempt 5) | run:v1:88e830d7...5309 | 2026-11-26 19:18:37Z to 19:30:30Z | docs/agent-runs/phase-15/run-A-hadoop-attempt5-deploy-engineer.md; reports/deployments/phase-15/A-hadoop-attempt5.record and A-hadoop-attempt5-evidence/ | about 0.45 (all A attempts) |
| A hadoop attempts 1-4 | FAILED (negative results) | see below | see below | run-A-hadoop-attempt{1,2,3,4}-deploy-engineer.md; A-hadoop-attempt{1..4}.record and -evidence/ | included in A |
| Human ER step | COMPLETED (off-cluster, human) | run:v1:35c93a61...00ce | 2026-11-26 | attempt-5 report, section "Human ER step" | 0 |
| F1 | FAILED SAFELY, unintended cause | run:v1:cac5ccfa...9f2c | 2026-11-26 20:39:11Z to 20:52:06Z | docs/agent-runs/phase-15/run-F1-spark-deploy-engineer.md; reports/deployments/phase-15/F1-spark-invalid-config.record and -evidence/ | about 0.09 |
| F0, F2 | NOT RUN (F2 blocked on EMR) | none | none | none | 0 |
| A spark-part-a and part-b | NOT RUN on EMR; run LOCALLY by the human (local mode) | local: run:v1:8dd5584e...b73c, run:v1:e780f2ff...ec07 | 2026-11-26 (no UTC times recorded) | docs/agent-runs/phase-15/local-spark-results.md | 0 |
| B | COMPLETED (attempt 1); scale-out and scale-in shown | run:v1:a538d9cc...5987 | 2026-11-26 21:09:13Z to 21:49:47Z | docs/agent-runs/phase-15/run-B-burst-deploy-engineer.md; reports/deployments/phase-15/B-hadoop-burst-attempt1.record and -evidence/ (timeseries-instance-groups.txt, cw-*.json) | about 0.52 |
| B0 | NOT RUN (human decision) | none | none | none | 0 |
| C | NOT RUN (no embedding consumer) | none | none | experiments/phase-15/C-not-run.yaml | 0 |
| D | COMPLETED, 3 levels (run by the human outside Claude) | p15-d-query-load-c1-20261127T070315Z-8ae0b7866258, -c5-20261127T070744Z-..., -c10-20261127T071124Z-... | 2026-11-27 07:03:15Z to 07:14:04Z (run.json) | experiments/results/p15-d-query-load-c{1,5,10}/<run-id>/ (sealed; SHA256SUMS verified) | not measured; expected cents (bound 0.50) |
| E | NOT RUN (fixture runtime) | none | none | experiments/phase-15/E-not-run.yaml | 0 |
| E9 real-DBLP extract and second run | NOT RUN (cut by the human for time) | none | none | none | 0 |
| NAT window | on 2026-11-26T01:58:55Z (NAT CreateTime); off 2026-11-27 between 04:19:42Z and 04:26:32Z | n/a | about 26.4 h | docs/agent-runs/phase-15/plan-infra-engineer.md, plans 6 and 7 | about 1.30 |

Phase total (estimated, excluding D): about USD 2.33 to 2.36 against the USD 8.00 phase bound. D's cost was not measured. Its marginal cost is ALB request processing for 12,170 requests over about 11 minutes on an already-running ALB and API task, expected to be cents. The range exists because B's 0.52 includes about 0.03 of NAT that is also inside the NAT window's 1.30. Every experiment stayed inside its own bound. B stays inside its 3.00 bound even if the whole NAT window is charged to it.

## Derived plots and tables (reproducible)

Regenerate everything with `bash experiments/phase-15/tools/make-plots.sh`. Check reproducibility with `bash experiments/phase-15/tools/make-plots.sh --check`, which regenerates into a temp directory and compares byte for byte. The tool is `experiments/phase-15/tools/derive_plots.py`, which uses only the Python 3 standard library and writes SVG by hand: no matplotlib, gnuplot, or other new dependency, and the output is deterministic. Which runs are plotted is set in `experiments/phase-15/plots/inputs.tsv`. Figure-specific caveats written from the evidence are in `experiments/phase-15/plots/caveats/`. The tool only reads raw files. From pipeline records it reads only non-identifying keys, so no account digits are copied.

| Figure (experiments/phase-15/plots/) | Shows | Raw source |
|---|---|---|
| b-timeline-sample-attempt1.svg (+ .tsv, .caption.txt) | B: CORE requested and running over time, ContainerPending max/avg, YARNMemoryAvailablePercentage min/avg, EMR step boundaries, UTC | reports/deployments/phase-15/B-hadoop-burst-attempt1-evidence/ (timeseries-instance-groups.txt, emr-list-steps.json, cw-*.json) and the B record |
| d-query-load.svg (+ .tsv, .caption.txt) | D: total and 2xx throughput, and 2xx p50/p95/p99, against clients | experiments/results/p15-d-query-load-c*/<run-id>/summary.txt and run.json; a new level such as c3 is picked up automatically |
| steps-a5-vs-b-sample.svg (+ .tsv, .caption.txt) | A attempt 5 against B: EMR step durations, and per-job reduce and map-side task LOWER BOUNDS from the S3 output listing | the A attempt-5 and B attempt-1 evidence (emr-list-steps.json, s3-ls-hadoop-output.txt) and records |

Launched map and reduce task counters (TOTAL_LAUNCHED_MAPS and TOTAL_LAUNCHED_REDUCES) were not captured in any evidence. The steps figure therefore shows only a lower bound: the highest part-r index + 1 per job. It shows 2 per job in A attempt 5 and up to 24 in B, which matches the configured 2 and 24 reducers. graph-export shows 8, matching the 8 export partitions in B.

## Phase 15 extension (approved 2026-11-27): manifests written, NOT RUN YET

No result below exists yet. Every value marked FILL-AFTER-RUN is refused by run-experiment.sh until it is filled from the deploy-engineer record.

| Exp | Manifest | Status |
|---|---|---|
| A-real hadoop, spark-part-a, spark-part-b | A-baseline/manifest-{hadoop,spark-part-a,spark-part-b}-real.json (input set dblp-real-10k, snapshot dblp-2026-10-03-tcs-v1, 9520 records) | not run |
| B-real burst | B-burst/manifest-hadoop-burst-real.json | not run |
| D c3 (4th level) | D-query-load/manifest-c3.json | not run (human) |
| F1 rerun (Scala 2.13 Spark bootstrap) | F-failure/manifest-f1-rerun-scala213.json | not run |
| F3 idempotency, F3b after restart | F-failure/manifest-f-idempotency.json, manifest-f-idempotency-after-restart.json (load-tests/idempotency-probe.sh) | not run (human) |
| F4 recovery (task stop) | F-failure/manifest-f-recovery-task-stop.json (load-tests/recovery-probe.sh) | not run (human) |
| F5 retry and dead-letter | none | NOT RUN in Phase 15: no SQS adapter or worker exists to consume a poison message |
| C embedding backlog | none (C-not-run.yaml) | NOT RUN in Phase 15: no embedding consumer, SQS adapter, worker subcommand, or Bedrock embedder |
| E retrieval modes, live | none (E-not-run.yaml) | NOT RUN in Phase 15: no live Neptune graph store, Bedrock synthesis, or S3 Vectors retrieval in aws mode; E is compared offline in Phase 16 |

C, live E, and F5 are not run because the human decided after the extension approval that aws mode will not be built in Phase 15. The evidence is infra-engineer's inventory of the missing application code (docs/agent-runs/phase-15/ext-plan8-infra-engineer.md, "PART 0 inventory"):
- the release loader;
- the Neptune loader client and a live Neptune graph store (UnavailableGraphStore today);
- the SQS adapter;
- the worker and load-release subcommands;
- the Bedrock embedder and synthesis client;
- S3 Vectors retrieval in aws mode;
- a JSON-lines copy of the Part B export tables.

Human command blocks for the human-run items:
- D c3: experiments/phase-15/D-query-load/human-commands.md.
- F3, F4 (stop-task), F3b, and the captures: experiments/phase-15/F-failure/human-commands.md.

EMR stage variables (hadoop versus Spark stages, snapshot, Spark bootstrap) are in A-baseline/plan.yaml (A_real.configuration_per_stage), B-burst/plan.yaml, and F-failure/plan.yaml (F1_rerun_scala213.configuration).

## A hadoop (attempt 5, COMPLETED)

- Execution dev-hadoop-793b7eb5ebd9-88e830d78b4e0ed8, SUCCEEDED, 19:18:56Z to 19:29:59Z. git_sha and jar_git_sha are 793b7eb5ebd9. Profile default, input set sample-v1, snapshot sample-manifest-v1.
- Cluster j-0263614EVHW7GTMVSA8 (emr-7.14.0): WAITING at 19:23:44Z (4 min 48 s overhead), TERMINATED at 19:29:41Z. Size: 1 primary + 2 core.
- Steps: dblp-jobs-1-6 took 62.6 s; source-jobs-2-3-45-7 took 168.1 s.
- Counters: dblp-extract 13 in, 7 accepted, 6 rejects. Pairs 285. Source-normalize 17 in, 11 accepted. Exact-id keys 20. Blocking: 17 blocks, 968 candidates (largest block 42, cap 500). Graph-export 1459.
- Managed scaling did not act (core stayed at 2). Deviation from the A plan: NAT was ON (since 01:58:55Z), not off. Attempt 5 is therefore an informal default-profile, NAT-on comparison point for B. It is not the B0 control.

### Attempts 1-4 (FAILED; no job ran in any of them)

| Attempt | Run ID | Record window | Cause |
|---|---|---|---|
| 1, try 1 | none | none | Refused by the clean-tree gate (an uncommitted human-gate.md edit). No execution, no record |
| 1, try 2 | run:v1:7d799915...6767 | 2026-11-25 22:30:33Z to 22:30:59Z | Step Functions role not authorized for elasticmapreduce:AddTags; no cluster created |
| 2 | run:v1:08612410...22f9 | 2026-11-26 02:08:55Z to 02:10:29Z | Service-linked role AWSServiceRoleForEMRCleanup missing; cluster TERMINATED_WITH_ERRORS after 2.5 s |
| 3 | run:v1:8b445b86...3023 | 2026-11-26 03:00:38Z to 03:02:10Z | "Service role scholarchain-dev-emr-service has insufficient EC2 permissions" (AmazonEMRServicePolicy_v2 request tag; fixed in plan 4) |
| 4 | run:v1:ef7a5b2b...7183 | 2026-11-26 11:10:43Z to 11:30:26Z | BOOTSTRAP_FAILURE on the primary node, undiagnosed at the time. Attributed to EMR primary and core security groups having no egress rules, because the plan-5 egress fix held in attempt 5. About USD 0.26 to 0.32 |

The records for attempts 1-4 carry status FAILED-CLUSTER-UNVERIFIED. Termination was verified independently, as each report states.

## Human ER step

ResolveMain ran off-cluster on the 968 candidates. ER run ID run:v1:35c93a61...00ce, policy er-policy-v5. Output: accepted 20, conflict 0, rejected 431, unresolved 517 (review-queue 500). The decisions directory was uploaded unmodified and contains _DECISIONS_MANIFEST.json.

## F1 (FAILED SAFELY, unintended cause)

- Execution dev-spark-part-a-0e9c79a117a5-cac5ccfa357fc5db FAILED (PipelineStepFailed), 20:39:28Z to 20:48:27Z. Script exit 4.
- Cluster j-01926183HMDU2DTC875X: ready at 20:43:45Z, TERMINATED at 20:47:21Z. Step s-044527619YVDVULEUS0B FAILED after 30.6 s.
- Safe failure: PASS. The step failed, 0 objects were written under bounded-smoke/spark/, the cluster terminated, the record was written, and alarm scholarchain-dev-pipeline-failed was in ALARM from 20:49:45Z.
- Intended cause (ConfigLoader rejects the missing graph.* keys): NOT OBSERVED. The actual cause was `java.lang.NoSuchMethodError: scala.Predef$.refArrayOps` at PartA.scala:1220, during argument parsing and before the config load. The Scala 3 / 2.13 jar met the Scala 2.12 Spark runtime on EMR 7.14.
- F2 recovery was not run on EMR. It would fail at the same line whatever the config.

## A Spark part-a and part-b (LOCAL MODE, off-cluster; not EMR)

Run by the human with `sbt sparkAnalytics/Test/runMain`, Spark local[4], Windows 11. Inputs: the attempt-5 Hadoop output and the ER decisions above; code version 793b7eb5ebd9. No experiment manifest existed for these local runs. They are a different configuration from the EMR manifests and are reported separately.

- Part A run:v1:8dd5584e...b73c: researchers 34, coauthorEdges 285, researchersWithMetrics 33, components 4 (largest 24), 1 singleton, largestComponentFraction 0.7273. All 24 invariants = 0.
- Part B run:v1:e780f2ff...ec07: communities 4, k-core 6 rounds, paths found 2 and disconnected 2. All 15 invariants = 0.
- Pinned values match spark-engineer's expectations (coauthorEdges 285, paths 2/2, pathHops 2).
- Derived graph shape differs from the hedged expectations, as observed: researchersWithMetrics 33 (expected 32), components 4 (expected 3), singletonResearchers 1 (expected 0), largestComponentFraction 0.727 (expected 0.75). Not adjusted; routed to the Phase 16 graph-correctness check.

## B (COMPLETED; elasticity shown)

- Execution dev-hadoop-b383a5f8005a-a538d9cca8460fae, SUCCEEDED, 21:09:32Z to 21:49:26Z.
- Profile burst: reducers 24, export partitions 8, shuffle 48, cooldown 600 s. git_sha b383a5f8005a, jar 793b7eb5ebd9.
- Cluster j-02986293U4DC4WG2PAH3: ready at 21:14:19Z, TERMINATED at 21:48:45Z. NAT available, with the data-subnet default route active at 21:07:31Z.
- Steps: dblp-jobs-1-6 took 214.4 s, source-jobs-2-3-45-7 took 570.1 s, burst-cooldown took 602.1 s.
- Application counters are identical to attempt 5 on every job.

The CloudWatch files record timestamps at -06:00. They are converted to UTC here, and the values are 5-minute buckets.

| Event | Instance-group evidence (timeseries-instance-groups.txt; list-instances) | Metric evidence (cw-*.json) |
|---|---|---|
| Scale-out, core 2 to 3 | Requested 2 at 21:19:30Z, 3 at 21:20:56Z. Node created at 21:21:35Z. RESIZING at 21:22:40Z. Running 3 at 21:23:56Z (node ready 21:23:41Z) | ContainerPending max 23 (21:15Z bucket), 56 (21:20Z), 142 (21:25Z). YARNMemoryAvailablePercentage 0. CoreNodesRunning min/max 2/3 (21:20Z bucket), 3/3 (21:25Z) |
| Scale-in, core 3 to 2 | Requested 3 at 21:26:38Z, 2 at 21:27:58Z (step 2 ended 21:27:42Z). RESIZING at 21:29:40Z. Node removed at 21:30:56Z. Running 2 at 21:31:19Z | ContainerPending max 0 from the 21:30Z bucket on. CoreNodesRunning 2/3 (21:30Z bucket), 2/2 from 21:35Z |

The gate (at least one scale-out and one scale-in with metric evidence) is SHOWN, in a single run. Core never exceeded the cap of 3. The scale-in finished before the cooldown step began (21:32:17Z).

## D: query load (COMPLETED, 3 levels)

The human ran D in Git Bash outside Claude through scripts/run-experiment.sh at git_sha 8ae0b7866258ab99d8723593deced506c3a9426d. Agents cannot reference the smoke API key variable. All three runs: status COMPLETED, command_exit 0, metrics EXPORTED, load_status COMPLETED, failed_workers 0, rows_malformed 0. Values below are copied from the sealed files, which experiment-engineer read and did not edit.

Checks made by experiment-engineer on 2026-11-27:
- `sha256sum -c SHA256SUMS` in each run directory: 8 of 8 files OK per level.
- `bash load-tests/query-load.sh --summarize <run-dir> | cmp - <run-dir>/summary.txt`: REPRODUCED for all three levels.

| Level | Run ID (experiments/results/p15-d-query-load-cN/) | run.json start to end | Measured window (warm-up 30 s excluded) |
|---|---|---|---|
| c1 | p15-d-query-load-c1-20261127T070315Z-8ae0b7866258 | 07:03:15Z to 07:05:47Z | 07:03:46.349Z to 07:05:46.349Z (120000 ms) |
| c5 | p15-d-query-load-c5-20261127T070744Z-8ae0b7866258 | 07:07:44Z to 07:10:19Z | 07:08:14.812Z to 07:10:14.812Z (120000 ms) |
| c10 | p15-d-query-load-c10-20261127T071124Z-8ae0b7866258 | 07:11:24Z to 07:14:04Z | 07:11:54.859Z to 07:13:54.859Z (120000 ms) |

Client results (summary.txt; measured window only; latencies in ms; nearest rank):

| Level | count | throughput_rps | throughput_2xx_rps | 2xx | 429 (share) | 5xx | transport | answered (of 2xx) | 2xx p50 | 2xx p95 | 2xx p99 | 2xx max |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| c1 | 709 | 5.908 | 2.000 | 240 | 469 (0.6615) | 0 | 0 | 240 | 90.713 | 101.626 | 113.471 | 128.441 |
| c5 | 3235 | 26.958 | 2.000 | 240 | 2995 (0.9258) | 0 | 0 | 240 | 95.264 | 142.895 | 202.648 | 259.508 |
| c10 | 5781 | 48.175 | 2.008 | 241 | 5540 (0.9583) | 0 | 0 | 241 | 125.712 | 148.295 | 509.357 | 1092.379 |

Every non-2xx response was 429 RATE_LIMITED (error_codes). Other 4xx: 0. abstained_2xx and other_answer_2xx: 0 at every level. All-request p50/p95/p99 by level: c1 87.587/98.664/110.268, c5 92.030/138.060/200.358, c10 122.019/140.674/148.295.

CloudWatch (metrics/cloudwatch-get-metric-data.json; 1-minute UTC buckets). The export files use -06:00 timestamps, converted here. ALB percentiles cover ALL requests, mostly 429s, so they cannot isolate 2xx server time.

| Level, UTC minutes | ALB RequestCount | ALB Target 4XX | TargetResponseTime p50 / p95 / p99 (ms) | ECS CPU % | ECS memory % |
|---|---|---|---|---|---|
| idle 06:58-07:02 | 0 | none | none | 0.21 to 0.22 | 21.875 |
| c1 07:03, 07:04, 07:05 | 257, 354, 273 | 158, 234, 182 | 1.18/8.53/17.29; 1.17/5.64/9.79; 1.07/4.78/15.48 | 4.85, 5.01, 2.39 | 22.17 to 22.72 |
| gap 07:06 | 0 | none | none | 0.26 | 22.75 |
| c5 07:07, 07:08, 07:09, 07:10 | 426, 1654, 1586, 388 | 384, 1534, 1466, 360 | 0.85/3.87/4.71; 0.89/3.75/5.48; 1.02/3.83/6.12; 1.08/6.78/23.31 | 1.59, 5.58, 5.08, 3.22 | 22.77 to 22.93 |
| c10 07:11, 07:12 | 1733, 2919 | 1652, 2799 | 0.95/2.81/4.18; 0.78/2.96/4.52 | 3.78, 6.44 | 22.95 |
| c10 07:13 | not exported | not exported | not exported | not exported | not exported |

- HTTPCode_Target_5XX_Count: no datapoints in any export (ALB publishes it only when non-zero). This is consistent with the client's 0 5xx.
- RunningTaskCount (Container Insights): no series in any export. Container Insights appears not to be enabled.
- Each export ends with its run, so its last one or two minutes were not yet published. The c1 and c5 tails are present in the next level's export, which overlaps. The c10 tail (07:13, about the last 55 s of its measured window) is in no export.

Cross-source timestamp check (read-only count of requests.csv rows per UTC minute):
- Per minute, client rows match ALB RequestCount closely: 07:04 354 vs 354, 07:08 1656 vs 1654, 07:09 1585 vs 1586, 07:12 2920 vs 2919.
- Over the c5 minutes 07:07-07:10: client 4053 + 1 preflight /healthz = 4054, ALB 4054.
- Over the c1 minutes: client 882 + 1 = 883, ALB 884.
- Differences at single minute edges (07:07 ALB +13, 07:10 ALB -11, 07:11 ALB +20) are consistent with the client clock being about 0.4 to 0.5 s ahead of the CloudWatch minute boundaries. This offset is inferred from the counts, not measured.
- Implied 2xx per full minute (ALB RequestCount minus Target 4XX): 120 at 07:04, 07:08, 07:09, 07:12. That is 2 per second, the configured rate limit.

Interpretation (observed, single run per level):
- 2xx throughput plateaus at the 2 req/s per-principal rate limit at every level: 2.000, 2.000, 2.008. Total throughput rises with clients (5.908, 26.958, 48.175 req/s), and the surplus is refused: the 429 share rises from 66% to 93% to 96%.
- No 5xx and no transport errors at any level. Every 2xx was ANSWERED (240, 240, 241), so the fixture answer path ran, not the unknown-researcher abstention.
- Client-side 2xx latency: p50 rises modestly (91, 95, 126 ms), while p99 grows (113, 203, 509 ms) and max reaches 1092 ms at c10 as concurrency rises.
  - Server-side ALB TargetResponseTime over all requests stays at p50 about 1 ms and p99 at most 23 ms (c5, 07:10).
  - The client latency is therefore dominated by the network path and the client host, which forks curl from 10 bash workers on Windows.
  - These metrics cannot tell whether the 2xx tail growth comes from the client host, the network, or the server. The ALB percentiles mix in 429s, and 2xx are only about 4% of c10 requests.
- ECS CPU stayed at or below 6.44% and memory at or below 22.95% on the API service.
- This is one API task in fixture mode (LocalFixture, in-process). It measures the rate limiter and the fixture answer path. It does not measure service capacity, ECS elasticity, or Graph-RAG retrieval or LLM latency.
- ECS task count is not shown. The metrics have no RunningTaskCount series, and the human did not paste the before and after describe-services lines. Dev's configured maximum is one api task, but it is not verified for this window.
- Gap: the two describe-services commands in the block below were either not run or their output was not pasted, so there is no ECS task-count evidence for D.

### How D was run (commands given to the human)

What D sends: POST /v1/query, synchronous, retrieval graphLimit 5, maxPathDepth 2, vectorLimit 5 (the smoke-test.sh check 4 shape), with the question "Who are the coauthors of Alice Adams?".
- Alice Adams is a LocalFixture researcher (LocalFixture.scala:51). The services test QueryApiSuite.scala:8-30 shows this question returns 200 ANSWERED, with non-empty claims that are each VERIFIED, cite evidence, and name Bob Brown, and overallStatus VERIFIED. That test body has no retrieval block; no test covers the exact bounded body.
- The earlier question named "Ada Sample 0001", who is not in the fixture. It would only have exercised the 200 ABSTAINED unknown-researcher early exit (QueryApiSuite.scala:142-150). Review-10 finding 1 corrected it before any run.
- requests.csv records answer_status for every 2xx row (ANSWERED, ABSTAINED, REFUSED, or UNPARSED; n/a for non-2xx). summary.txt counts answered_2xx, abstained_2xx, and other_answer_2xx, so the path each 2xx took is visible.
- If a run is interrupted, the summary uses the time it actually ran: measure_end_utc = min(planned end, load end), and planned_measure_end_utc is kept.

About the API key: the Terraform secret `scholarchain/dev/api-key-digests` holds SHA-256 digests, not keys. A digest does not authenticate, so the plaintext smoke key cannot come from Secrets Manager. Use the plaintext key you generated when you stored its digest. Do not run get-secret-value on that secret for this purpose.

```bash
cd "/c/Users/figge/OneDrive/Desktop/UIC Folder/CS 441/CS_441-Scholar_Chain"
git status --porcelain     # must print nothing (untracked experiments/results/ is allowed)
bash load-tests/query-load.sh --self-test | tail -n 1     # expect: SELF-TEST RESULT status=PASSED

aws sso login --sso-session scholarchain
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
export SCHOLARCHAIN_AWS_REGION=us-east-1
export SCHOLARCHAIN_AWS_READONLY_PROFILE=scholarchain-readonly
export SCHOLARCHAIN_SMOKE_BASE_URL="http://$(aws elbv2 describe-load-balancers --names scholarchain-dev-api --query 'LoadBalancers[0].DNSName' --output text --profile scholarchain-readonly --region us-east-1)"
echo "$SCHOLARCHAIN_SMOKE_BASE_URL"     # expect http://scholarchain-dev-api-<id>.us-east-1.elb.amazonaws.com
# Alternative if you have Terraform state access (runtime is a map, so -raw does not work on it):
#   terraform -chdir=infra/terraform/envs/dev output -json runtime     (copy alb_base_url)

read -rs -p 'Smoke API key (input hidden): ' SCHOLARCHAIN_SMOKE_API_KEY; echo
export SCHOLARCHAIN_SMOKE_API_KEY

aws ecs describe-services --cluster scholarchain-dev --services scholarchain-dev-api --query 'services[0].[desiredCount,runningCount]' --output text --profile scholarchain-readonly --region us-east-1; date -u +%FT%TZ

bash scripts/run-experiment.sh experiments/phase-15/D-query-load/manifest-c1.json     # 30 s warm-up + 120 s
sleep 60
bash scripts/run-experiment.sh experiments/phase-15/D-query-load/manifest-c5.json     # 30 s warm-up + 120 s
sleep 60
bash scripts/run-experiment.sh experiments/phase-15/D-query-load/manifest-c10.json    # 30 s warm-up + 120 s

aws ecs describe-services --cluster scholarchain-dev --services scholarchain-dev-api --query 'services[0].[desiredCount,runningCount]' --output text --profile scholarchain-readonly --region us-east-1; date -u +%FT%TZ
unset SCHOLARCHAIN_SMOKE_API_KEY

for d in experiments/results/p15-d-query-load-c*/*/; do
  echo "== $d"
  grep -h -e '"run_id"' -e '"git_sha"' -e '"start_utc"' -e '"end_utc"' -e '"status"' -e '"command_exit"' "$d/run.json"
  cat "$d/load-window.txt" "$d/summary.txt"
  bash load-tests/query-load.sh --summarize "$d" | cmp - "$d/summary.txt" && echo REPRODUCED
done
```

Paste back:
- the output of the final loop: run.json times and status, load-window.txt, summary.txt (including answered_2xx, abstained_2xx, other_answer_2xx, and answer_statuses), and REPRODUCED for each level;
- the two describe-services lines with their UTC times;
- the `[run-experiment] RESULT` line of each run;
- any FAIL line. A failed or refused run is kept and reported, never rerun silently.

Do not commit or edit anything under experiments/results/ before experiment-engineer has read it.

Fallback, only if run-experiment.sh refuses for a reason you cannot fix: run the generator directly into a fresh directory. This form has no manifest copy, run.json, metrics export, or seal, and is reported as such.

```bash
ID=p15-d-query-load-c1
RUN_DIR="experiments/results/$ID/$ID-$(date -u +%Y%m%dT%H%M%SZ)-$(git rev-parse --short=12 HEAD)-direct"
mkdir -p "experiments/results/$ID" && mkdir "$RUN_DIR"
SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR="$PWD/$RUN_DIR" SCHOLARCHAIN_EXPERIMENT_MAX_CONCURRENCY=1 SCHOLARCHAIN_EXPERIMENT_MAX_DURATION_SECONDS=300 bash load-tests/query-load.sh dev --clients=1 --duration=120 --warmup=30 2>&1 | tee "$RUN_DIR/command.log"
# c5 / c10: ID=p15-d-query-load-c5 or -c10, MAX_CONCURRENCY=5 or 10, --clients=5 or 10
```

Honest-measurement caveats for D:
- Rate limit: 2 req/s per principal, burst 10 (ServiceSettings defaults; no Terraform override). Requests are sent back to back with one key. Every level whose request rate exceeds 2/s is mostly 429s. That is likely true even for c1 if a round trip is under 500 ms. 2xx throughput should plateau near 2 req/s, and the 429 counts measure the limiter, not capacity.
- Dev has one api task. No ECS scale-out is expected; describe-services before and after records this.
- Fixture mode: LocalFixture answers in-process, so there is no Neptune, vector, or LLM latency. The 2xx latency is the fixture answer path, verified per row by answer_status. If abstained_2xx or other_answer_2xx is non-zero, those 2xx rows took a different path; this is reported, not filtered out.
- Client latency includes the internet path from your machine. ALB TargetResponseTime in metrics/ is the server-side view.
- run-experiment.sh exports metrics right after each run, with the window ending 5 minutes later. The last minute or two of ALB data may not be published yet at export time.

## Limitations

This is the single consolidated list for every Phase 15 result above. Items marked (extension) may change when the 2026-11-27 extension runs land. Until then, they describe the results as they stand.

1. **Fixture mode.** The runtime answers from the in-process LocalFixture (human decision, option A). D therefore measures no Neptune, S3 Vectors, Bedrock embedding, or LLM latency, and no DynamoDB throttling. The rows of the specification's D metric list that need aws mode (Neptune latency, DynamoDB throttles, vector-query latency, LLM latency) are not measured. C (embedding backlog), live E (retrieval modes), and F5 are NOT RUN in Phase 15. After the extension approval, the human decided not to build aws mode in Phase 15, because the application code it needs does not exist (docs/agent-runs/phase-15/ext-plan8-infra-engineer.md, "PART 0 inventory"). E is compared offline in Phase 16.
2. **One API task.** Dev runs one api task, and no ECS service scaling policy acted during D. D shows no ECS elasticity. The only demonstrated scale-out and scale-in is EMR managed scaling in B.
3. **The rate limiter dominates D.** One API key and a per-principal token bucket of 2 req/s with burst 10 cap 2xx throughput at about 2 req/s at every level (2.000, 2.000, 2.008). Most requests above that rate are 429s: 66 %, 93 %, and 96 % at c1, c5, and c10. D measures the limiter and the fixture answer path, not service capacity. The levels are 1, 5, and 10, not the specification's 1/10/50/100. The 4th level (c3) has a manifest but has not run (extension).
4. **Spark on EMR was blocked.** F1 showed that the Scala 3 / 2.13 jar fails on the EMR 7.14 Scala 2.12 Spark runtime (NoSuchMethodError at PartA.scala:1220), before the config load. A spark-part-a and part-b never ran on EMR, the intended F1 ConfigLoader rejection was not observed, and F2 recovery was not run (extension: a Scala 2.13 Spark bootstrap and the F1 rerun and A-real Spark manifests are prepared; results pending).
5. **Synthetic data.** Every EMR run so far (A attempt 5, F1, B) used the sample-v1 corpus: 29,249 bytes, 6 records in dblp-sample.xml. B's scale-out came from the burst profile's 24 reducers, not from data volume. No throughput-per-record figure is meaningful at this size (extension: input set dblp-real-10k is ready, with 9520 real DBLP records, 28414 mentions, and an estimated 215272 candidates; the A-real and B-real runs are pending).
6. **No B0 control.** The B0 null-control run (default profile, NAT on) was not run (human decision). A attempt 5 is an informal default-profile comparison with NAT on, but it ran at a different time and is not a control. B's scale event is therefore attributed to the burst profile by design and by the counters, not by a controlled comparison.
7. **Container Insights is off.** At commit c0a35cf, the ECS cluster sets containerInsights to disabled, so there is no RunningTaskCount series. D has no ECS task-count evidence: the before and after describe-services lines were not pasted back. The c3 and F4 command blocks (experiments/phase-15/D-query-load/human-commands.md and F-failure/human-commands.md) capture task counts directly with timestamps.
8. **Local Spark has no manifest.** The Part A and Part B results (run:v1:8dd5584e...b73c, run:v1:e780f2ff...ec07) came from local mode (Spark local[4], Windows 11). They were run by the human without an experiment manifest and without UTC start and end times. They are a different configuration from EMR and are reported separately, not as Experiment A.
9. **Client latency comes from a Windows host.** D latency was measured by curl, forked from bash workers on the human's Windows machine, over the internet to us-east-1. It includes the network path and client-side contention. Server-side ALB TargetResponseTime mixes in the 429s, so the source of the 2xx tail growth (509 ms p99 at c10) cannot be isolated. Each level's 2xx p99 rests on its top 3 samples. The client clock offset (about 0.4 to 0.5 s) is inferred from per-minute counts, not measured.
10. **Costs are estimates.** Every cost is an estimate from unit prices: m5.xlarge about USD 0.24 per node-hour with the EMR uplift, and NAT about USD 0.05 per hour. None is checked against billing or Cost Explorer. D's cost was not measured.
11. **Launched task counts were not captured.** The pipeline prints application counters only. The step logs sit in the KMS-encrypted log bucket that the read-only profile cannot decrypt. Map and reduce task counts are shown only as lower bounds from the S3 output listing (steps-a5-vs-b-sample.svg). Hadoop shuffle bytes and Spark shuffle were not captured.
12. **Coarse metric resolution.** The classic EMR CloudWatch metrics used for B are 5-minute buckets, and the instance-group samples are 71 to 214 s apart. Each scaling edge is therefore known to within one poll or bucket, not to the second.
13. **One run per configuration.** No configuration was repeated, so no spread or confidence interval is reported. A's attempts 1-4 failed before any job ran and contribute no performance data.
14. **Run IDs were filled after the runs.** By orchestrator decision, pipeline run IDs and metrics windows were copied from the records after each run instead of being pre-registered. No run-experiment.sh collection was made for A, F1, or B. Their raw evidence is deploy-engineer's read-only captures.
15. **Gaps in the D metric exports.** The c10 export ends before its last measured minute (07:13), so about 55 s of c10 have no ALB or ECS datapoints.
16. **F covers less than the specification.** The only F run so far is an input-validation failure, and its cause was the runtime mismatch, not the config. Idempotency (F3) and worker termination and recovery (F4) have not run yet; they have manifests and self-tested probes. Retry and dead-letter (F5) is NOT RUN in Phase 15, because no SQS adapter or worker exists to consume a poison message (same inventory as item 1). When F3 runs, it tests the in-memory, single-task key store; that store does not survive a task replacement by design (Records.scala:103-107).
