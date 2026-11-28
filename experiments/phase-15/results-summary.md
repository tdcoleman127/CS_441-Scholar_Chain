# Phase 15 experiment results summary

Owner: experiment-engineer. Written 2026-11-26 and updated 2026-11-27 (D results, derived plots, extension manifests, consolidated Limitations section at the end) and 2026-11-28 (extension results on real DBLP data, D c3, F1 rerun, F3, F3b, F4; refreshed plots), from the committed run reports, deployment records, evidence directories, and sealed runs. The 2026-11-28 update was written offline from committed evidence at HEAD 8894934; no AWS call and no run was made for it. No value below was measured by experiment-engineer itself. All times UTC. All costs are ESTIMATES (not checked against billing). Account IDs are omitted.

**Which dataset.** Every EMR result is labelled with its input: `sample-v1` is the SYNTHETIC sample corpus (29,249 bytes); `dblp-real-10k` is the REAL DBLP extract (9520 records, snapshot dblp-2026-10-03-tcs-v1). D, F3, F3b, and F4 use the runtime FIXTURE (LocalFixture), not pipeline data. Each plot prints its dataset in its subtitle and caption.

**Run IDs were filled AFTER the runs (orchestrator decision).** The design called for pre-registered run IDs. Instead run-bounded-pipeline.sh generated them (docs/agent-runs/phase-15/run-A-hadoop-attempt1-deploy-engineer.md, try 1). The `pipeline_run_id` and metrics window in each manifest were copied from the deploy-engineer record after the run. Window rule: record `started_utc` minus 10 min to record `ended_utc` plus 10 min.

**Collection status.** No `scripts/run-experiment.sh` metrics collection was made for any EMR run (A, B, F1, or the extension's A-real, B-real, and F1 rerun). The raw evidence for those is deploy-engineer's read-only captures under `reports/deployments/phase-15/` (each directory has a `SHA256SUMS`; all 7 real-data directories re-verified OK on 2026-11-28). D, F3, F3b, and F4 were collected by the human through run-experiment.sh into sealed directories under `experiments/results/` (all 8 re-verified OK). Every filled pipeline manifest passes the run-experiment.sh parser (`validate-manifest.sh`), so a later read-only metrics collection is possible while CloudWatch keeps the data (1-minute data for 15 days, 5-minute data for 63 days).

## Status table

| Exp | Status | Run ID | Window (record start to end) | Evidence | Est. cost USD |
|---|---|---|---|---|---|
| A hadoop | COMPLETED (attempt 5) | run:v1:88e830d7...5309 | 2026-11-26 19:18:37Z to 19:30:30Z | docs/agent-runs/phase-15/run-A-hadoop-attempt5-deploy-engineer.md; reports/deployments/phase-15/A-hadoop-attempt5.record and A-hadoop-attempt5-evidence/ | about 0.45 (all A attempts) |
| A hadoop attempts 1-4 | FAILED (negative results) | see below | see below | run-A-hadoop-attempt{1,2,3,4}-deploy-engineer.md; A-hadoop-attempt{1..4}.record and -evidence/ | included in A |
| Human ER step | COMPLETED (off-cluster, human) | run:v1:35c93a61...00ce | 2026-11-26 | attempt-5 report, section "Human ER step" | 0 |
| F1 | FAILED SAFELY, unintended cause | run:v1:cac5ccfa...9f2c | 2026-11-26 20:39:11Z to 20:52:06Z | docs/agent-runs/phase-15/run-F1-spark-deploy-engineer.md; reports/deployments/phase-15/F1-spark-invalid-config.record and -evidence/ | about 0.09 |
| F0, F2 | NOT RUN (F2 blocked on EMR) | none | none | none | 0 |
| A spark-part-a and part-b (sample-v1) | NOT RUN on EMR for sample-v1; run LOCALLY by the human (local mode). On real data they ran on EMR in the extension (rows below) | local: run:v1:8dd5584e...b73c, run:v1:e780f2ff...ec07 | 2026-11-26 (no UTC times recorded) | docs/agent-runs/phase-15/local-spark-results.md | 0 |
| B | COMPLETED (attempt 1); scale-out and scale-in shown | run:v1:a538d9cc...5987 | 2026-11-26 21:09:13Z to 21:49:47Z | docs/agent-runs/phase-15/run-B-burst-deploy-engineer.md; reports/deployments/phase-15/B-hadoop-burst-attempt1.record and -evidence/ (timeseries-instance-groups.txt, cw-*.json) | about 0.52 |
| B0 | NOT RUN (human decision) | none | none | none | 0 |
| C | NOT RUN (no embedding consumer) | none | none | experiments/phase-15/C-not-run.yaml | 0 |
| D | COMPLETED, 3 levels (run by the human outside Claude) | p15-d-query-load-c1-20261127T070315Z-8ae0b7866258, -c5-20261127T070744Z-..., -c10-20261127T071124Z-... | 2026-11-27 07:03:15Z to 07:14:04Z (run.json) | experiments/results/p15-d-query-load-c{1,5,10}/<run-id>/ (sealed; SHA256SUMS verified) | not measured; expected cents (bound 0.50) |
| E | NOT RUN (fixture runtime) | none | none | experiments/phase-15/E-not-run.yaml | 0 |
| E9 real-DBLP extract and second run | Cut by the human for time on 2026-11-26; reinstated by the extension and RUN on 2026-11-28 as A-real and B-real (rows below) | see below | see below | see below | see below |
| NAT window | on 2026-11-26T01:58:55Z (NAT CreateTime); off 2026-11-27 between 04:19:42Z and 04:26:32Z | n/a | about 26.4 h | docs/agent-runs/phase-15/plan-infra-engineer.md, plans 6 and 7 | about 1.30 |
| **Extension, 2026-11-28** | | | | | |
| A-real hadoop (dblp-real-10k) | COMPLETED | run:v1:085b7b1f...73db | 02:18:22Z to 02:34:30Z | run-A-real-hadoop-deploy-engineer.md; A-real-hadoop-attempt1.record and -evidence/ | about 0.18 |
| A-real ER (off-cluster, human) | COMPLETED | run:v1:80a77099...f8e0 | 2026-11-28 (no UTC times recorded) | run-A-real-hadoop-deploy-engineer.md, section "Human ER step" | 0 |
| A-real spark-part-a | COMPLETED | run:v1:fba48062...77db (Part A run:v1:85b2b088...47aa) | 03:07:40Z to 03:20:56Z | A-real-spark-part-a-attempt1.record and -evidence/ | about 0.14 |
| A-real spark-part-b attempt 1 | FAILED (k-core cap 20) | run:v1:e2a6447d...6d2c | 03:23:37Z to 03:36:20Z | A-real-spark-part-b-attempt1.record and -evidence/ | about 0.14 |
| F1 rerun (scala213) | FAILED SAFELY, ConfigLoader path | run:v1:2eb32689...f250 | 03:43:43Z to 03:52:18Z | F1-spark-part-a-invalid-config-attempt2.record and -evidence/ | about 0.10 |
| B-real attempt 1 (burst) | FAILED in job 5 (AM exit 154); scale-out observed | run:v1:6646ad4e...32bc | 03:58:30Z to 04:17:11Z | B-hadoop-burst-real-attempt1.record and -evidence/ | about 0.25 |
| A-real spark-part-b attempt 2 (repair 6) | COMPLETED | run:v1:a952896a...1f99 (Part B run:v1:5d75852e...239e) | 07:48:30Z to 07:59:01Z | run-A-real-partb-B-real-attempt2-deploy-engineer.md; A-real-spark-part-b-attempt2.record and -evidence/ | about 0.12 |
| B-real attempt 2 (burst) | COMPLETED; scale-out and scale-in observed | run:v1:ee3721ae...515e | 08:02:24Z to 08:49:39Z | same report; B-hadoop-burst-real-attempt2.record and -evidence/ | about 0.61 |
| D c3 | COMPLETED (human) | p15-d-query-load-c3-20261128T031023Z-252ff067a1ce | 03:10:23Z to 03:12:59Z | experiments/results/p15-d-query-load-c3/ (sealed) | cents |
| F3 idempotency | ALL_MATCH (human) | p15-f-idempotency-20261128T031713Z-135dafb11f34 | 03:17:13Z to 03:17:18Z | experiments/results/p15-f-idempotency/ (sealed) | cents |
| F4 recovery (task stop) | RECOVERED_STABLE (human) | p15-f-recovery-task-stop-20261128T031801Z-058da0ecdd61 | 03:18:01Z to 03:20:20Z | experiments/results/p15-f-recovery-task-stop/ (sealed); p15-f-recovery-human-capture.txt | cents |
| F3b attempt 1 | FAILED (key unset, nothing sent) | p15-f-idempotency-after-restart-20261128T034326Z-1a37b69fd086 | 03:43:26Z to 03:43:27Z | experiments/results/p15-f-idempotency-after-restart/ (sealed) | 0 |
| F3b attempt 2 | ALL_MATCH; key store fresh after restart | p15-f-idempotency-after-restart-20261128T034411Z-1a37b69fd086 | 03:44:11Z to 03:44:18Z | same directory (sealed) | cents |
| NAT window 2 (plan 8) | ON since the plan-8 apply (after 2026-11-27T21:39Z; exact NAT CreateTime NOT_OBSERVED); still on at the last evidence | n/a | at most about 23.3 h by 2026-11-28T20:57Z | human-gate.md (plan 8); run-A-real-partb-B-real-attempt2-deploy-engineer.md ("NAT gateway still on") | about 1.2 per day |

The cost of each extension EMR run that deploy-engineer did not estimate (part-a, part-b attempt 1, F1 rerun, B-real attempt 1) is estimated here with the same method: cluster lifetime from emr-describe-cluster-final.json (Creation to End) x 3 nodes x about USD 0.24 per node-hour, plus the observed fourth core node for B-real attempt 1.

Extension total (estimated): about USD 4.0 of the USD 12 extension bound, with NAT still on (the orchestrator's running figure in the 2026-11-28 work order). The itemized estimate from evidence is lower: EMR runs about 1.54 (0.18 + 0.14 + 0.14 + 0.10 + 0.25 + 0.12 + 0.61) plus NAT window 2 at most about 1.17 through 2026-11-28T20:57Z (at most about 23.3 h at about USD 0.05/h; NAT data processing not measured) plus cents for D c3, F3, F3b, and F4, so about USD 2.7 at that time. No evidence itemizes the remaining difference of about 1.3 (candidates: NAT hours after 20:57Z, NAT data processing, Container Insights, other plan-8 resources). USD 4.0 is kept as the conservative figure. NAT adds about USD 1.2 per day until it is turned off. Each extension share stayed inside its proposed bound: B-real both attempts about 0.86 of 1.50; part-b both attempts about 0.26 of 0.80; F1 rerun about 0.10 of 0.40.

Phase total before the extension (estimated, excluding D): about USD 2.33 to 2.36 against the USD 8.00 phase bound. D's cost was not measured. Its marginal cost is ALB request processing for 12,170 requests over about 11 minutes on an already-running ALB and API task, expected to be cents. The range exists because B's 0.52 includes about 0.03 of NAT that is also inside the NAT window's 1.30. Every experiment stayed inside its own bound. B stays inside its 3.00 bound even if the whole NAT window is charged to it.

## Derived plots and tables (reproducible)

Regenerate everything with `bash experiments/phase-15/tools/make-plots.sh`. Check reproducibility with `bash experiments/phase-15/tools/make-plots.sh --check`, which regenerates into a temp directory and compares byte for byte. The tool is `experiments/phase-15/tools/derive_plots.py`, which uses only the Python 3 standard library and writes SVG by hand: no matplotlib, gnuplot, or other new dependency, and the output is deterministic. Which runs are plotted is set in `experiments/phase-15/plots/inputs.tsv`. Figure-specific caveats written from the evidence are in `experiments/phase-15/plots/caveats/`. The tool only reads raw files. From pipeline records it reads only non-identifying keys, so no account digits are copied.

| Figure (experiments/phase-15/plots/) | Dataset | Shows | Raw source |
|---|---|---|---|
| b-timeline-sample-attempt1.svg (+ .tsv, .caption.txt) | SYNTHETIC sample-v1 | B: CORE requested and running over time, scale-out and scale-in marks, ContainerPending max/avg, YARNMemoryAvailablePercentage min/avg, EMR step boundaries, UTC | reports/deployments/phase-15/B-hadoop-burst-attempt1-evidence/ (timeseries-instance-groups.txt, emr-list-steps.json, cw-*.json) and the B record |
| b-timeline-real-attempt2.svg (+ .tsv, .caption.txt) | REAL dblp-real-10k | B-real attempt 2: the same panels (only cw-ContainerPending.json was captured, so the memory panel is empty) | B-hadoop-burst-real-attempt2-evidence/ and record |
| b-timeline-real-attempt1-failed.svg (+ .tsv, .caption.txt) | REAL dblp-real-10k | B-real attempt 1 (FAILED), kept as a negative result: scale-out mark, failed step 2, termination | B-hadoop-burst-real-attempt1-evidence/ and record |
| steps-a5-vs-b-sample.svg (+ .tsv, .caption.txt) | SYNTHETIC sample-v1 | A attempt 5 against B: EMR step durations, launched reduce and map tasks per job | the A attempt-5 and B attempt-1 evidence (emr-list-steps.json, pipeline-stdout-redacted.log, s3-ls-hadoop-output.txt) and records |
| steps-a-real-vs-b-real.svg (+ .tsv, .caption.txt) | REAL dblp-real-10k | A-real (default) against B-real attempt 2 (burst): step durations 76.6 / 200.1 s against 252.5 / 840.1 / 602.1 s, launched tasks, and the application counters in the .tsv | A-real-hadoop-attempt1-evidence/, B-hadoop-burst-real-attempt2-evidence/ and records |
| d-query-load.svg (+ .tsv, .caption.txt) | runtime FIXTURE | D: total and 2xx throughput, and 2xx p50/p95/p99, against clients; now 4 levels (1, 3, 5, 10) | experiments/results/p15-d-query-load-c*/<run-id>/summary.txt and run.json |

Changes on 2026-11-28 (generator and inputs; no raw file changed): every figure prints its dataset; timelines mark scale-out and scale-in, derived only from changes in the CORE running count between two samples of a RUNNING or WAITING cluster (start-up provisioning and termination are excluded), shaded from the last sample before the change to the first sample that shows it; a missing CloudWatch average prints n/a. `make-plots.sh --check` after the regeneration: REPRODUCED, 18 of 18 files SAME.

**Correction.** Earlier versions of this summary and of the steps figure said that launched map and reduce task counters (TOTAL_LAUNCHED_MAPS, TOTAL_LAUNCHED_REDUCES) were not captured in any evidence, and plotted only lower bounds from the S3 output listing. That was wrong. The counters were in the framework=TreeMap(...) of every COUNTERS line in every pipeline-stdout-redacted.log, including the sample runs. The steps figures now plot the launched counts, and the lower bounds stay in the .tsv as a cross-check. Values:
- Sample: A attempt 5 launched 2 reduces per job; B launched 24 per job and 8 for graph-export.
- Real data: A-real launched 2 reduces per job and 3 for graph-export; B-real attempt 2 launched 24 per job, 29 for exact-ids, and 8 for graph-export. Launched counts include failed, killed, and speculative attempts, which is consistent with 29 > 24, but the counters do not say which.

## Phase 15 extension (approved 2026-11-27): run 2026-11-28

The pipeline manifests below were filled after the runs from the deploy-engineer records (run ID; window = record start - 10 min to end + 10 min). Following the plan's record_paths rule (a rerun gets a new manifest and the failed attempt keeps its own), each failed first attempt keeps the original manifest. Each second attempt has a new manifest: part-b attempt 2 because repair 6 changed its configuration, and B-real attempt 2 because it is a rerun. The D c3 and F3/F3b/F4 manifests had nothing to fill and are unchanged; each equals the copy sealed in its run directory (cmp).

| Exp | Manifest | Status |
|---|---|---|
| A-real hadoop | A-baseline/manifest-hadoop-real.json | COMPLETED |
| A-real spark-part-a | A-baseline/manifest-spark-part-a-real.json | COMPLETED (not an F2 recovery: it ran before the F1 rerun) |
| A-real spark-part-b attempt 1 | A-baseline/manifest-spark-part-b-real.json | FAILED (k-core did not finish in 20 rounds), kept |
| A-real spark-part-b attempt 2 | A-baseline/manifest-spark-part-b-real-attempt2.json (new) | COMPLETED |
| B-real attempt 1 | B-burst/manifest-hadoop-burst-real.json | FAILED in job 5, kept |
| B-real attempt 2 | B-burst/manifest-hadoop-burst-real-attempt2.json (new) | COMPLETED |
| D c3 (4th level) | D-query-load/manifest-c3.json (unchanged) | COMPLETED (human) |
| F1 rerun (Scala 2.13 Spark bootstrap) | F-failure/manifest-f1-rerun-scala213.json | FAILED SAFELY on the ConfigLoader path |
| F3 idempotency; F3b after restart | F-failure/manifest-f-idempotency.json, manifest-f-idempotency-after-restart.json (unchanged) | F3 ALL_MATCH; F3b attempt 1 FAILED, attempt 2 ALL_MATCH |
| F4 recovery (task stop) | F-failure/manifest-f-recovery-task-stop.json (unchanged) | RECOVERED_STABLE |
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

Sources for this section: the two deploy-engineer reports in docs/agent-runs/phase-15/ (run-A-real-hadoop-deploy-engineer.md and run-A-real-partb-B-real-attempt2-deploy-engineer.md); repair-06-infra-engineer.md and review-16.md; the records and evidence directories under reports/deployments/phase-15/; and the sealed runs under experiments/results/. No separate run reports exist in docs/agent-runs/phase-15/ for part-a, part-b attempt 1, the F1 rerun, B-real attempt 1, D c3, F3, F3b, or F4. For those, the records, evidence, and sealed runs are the only sources, together with the commit messages that added them.

### A-real: end to end on EMR on real DBLP data (dblp-real-10k)

The chain ran end to end: hadoop on EMR, then entity resolution off-cluster, then spark-part-a and spark-part-b on EMR, each consuming the previous output. All four used dblp-real-10k: snapshot dblp-2026-10-03-tcs-v1, 9520 inproceedings records, input-set manifest sha256 badab59a...ae73, 6 objects, 4,881,441 bytes. Every record's snapshot= line reads dblp-2026-10-03-tcs-v1. The Spark records carry input_set=sample-v1, which is the script's label for Spark stages: they take no input set, and their inputs are the A-real outputs. They are not relabelled.

1. **Hadoop** (run:v1:085b7b1f...73db; git_sha = jar 89e77b4de751; default profile; 1 primary + 2 core m5.xlarge).
   - Execution 02:18:42Z to 02:33:57Z, SUCCEEDED. Cluster j-078176230INHOE019CI0 ready 02:23:01Z, TERMINATED 02:33:19Z.
   - Steps (emr-list-steps.json): dblp-jobs-1-6 76.6 s; source-jobs-2-3-45-7 200.1 s.
   - Counters (pipeline stdout; derived into plots/steps-a-real-vs-b-real.tsv):
     - dblp-extract: 9520 in and 9520 accepted, 0 rejected.
     - team-extract: 9520 teams, 28414 author-papers, 37436 emitted pairs, OVERSIZE_TEAM 0.
     - source-normalize (the synthetic side sources): 17 in, 11 accepted, 6 rejected.
     - exact-ids: 21899 keys, 1308 linked.
     - blocking-candidates: 15554 blocks and 215511 CANDIDATES (dataset estimate 215272, +0.11 %); largest block m|li|j 104, cap 500.
     - graph-export: 350816.
   - Launched reduces: 2 per job (3 for graph-export).
   - Managed scaling: the requested core count first shows 3 in the 02:29:13Z sample, when the cluster was already TERMINATING. No third node ran.
2. **Entity resolution, off-cluster** (human; ER run:v1:80a77099...f8e0; policy er-policy-v5; sbt -J-Xmx6g).
   - Input: the concatenated 215511 candidates.
   - Output: accepted 30500, conflict 1603, rejected 25881, unresolved 157527 (sum 215511), review-queue 500, malformed 0.
   - Decisions uploaded unmodified (with _DECISIONS_MANIFEST.json).
   - Memory use and wall time were not reported: NOT_OBSERVED.
3. **spark-part-a** (run:v1:fba48062...77db; Part A output run:v1:85b2b088...47aa; scala213 bootstrap; git_sha 252ff067, jar 89e77b4).
   - Cluster j-0198381ETFH81HFE77Q: lifetime 703 s, ready after 319 s. Step COMPLETED in 168.3 s (03:14:19.790Z to 03:17:08.044Z).
   - Entity counts (am-stdout-PART-lines-redacted.txt): mentions 28414; researchers 23150 (1305 merged); works 9520; authored 28414.
   - ER links: 30500 accepted ER records; 30206 mention links applied, 1 dangling; 293 work links not applied.
   - Pairs and edges: 37436 pairs kept (0 excluded); 36594 coauthor edges; maximum joint publications 12.
   - Graph shape: 5209 components, the largest of 7948 researchers; 795 singleton researchers; graphCcIterations 16; maximum distinct coauthors 163.
   - Invariants: all 24 = 0.
4. **spark-part-b attempt 1: FAILED** (run:v1:e2a6447d...6d2c; kcore_max_rounds 20).
   - The step FAILED after 122.4 s. The AM raised "java.lang.IllegalStateException: k-core peeling did not finish within 20 rounds" (GraphAlgorithms.scala:105) at 03:31:48Z.
   - It had already written part of its export (communities, community-membership, and cross-community-edges) under part-b run=run-v1-75e02c42... (s3-ls-part-b-prefix.txt). That directory remains (see "Partial directories").
5. **spark-part-b attempt 2: COMPLETED** (run:v1:a952896a...1f99; Part B output run:v1:5d75852e...239e; git_sha 9f174de, jar ce6209f; kcore_max_rounds 200, step timeout 3600 s).
   - Cluster j-01972152CP6F32ATNH3O 07:48:52Z to 07:58:36Z. Step COMPLETED in 172.3 s.
   - Communities: 7233 (largest 74, 815 singletons); 7381 cross-community edges; label propagation ran 7 iterations and converged.
   - **kcoreRounds 44**, maximum coreness 12. Coreness counts: 0=795 1=4360 2=6416 3=5495 4=3413 5=1540 6=613 7=270 8=130 9=44 10=49 11=12 12=13.
   - Paths: found 0, disconnected 0, beyond-depth 0, **endpoint-missing 4**, path-evidence rows 0.
   - Export rows: researchers 23150, works 9520, coauthor-edges 36594, edge-supporting-works 37436, communities 7233.
   - invariantStatus=pass (15 invariants, 0 violations).

**k-core and repair 6.** Part B's k-core needed 44 rounds on the real graph (maximum coreness 12), so the cap of 20 failed attempt 1. Repair 6 (ce6209f, infra-engineer; review 16 APPROVE; accepted by the human in human-gate.md) raised SPARK_KCORE_MAX_ROUNDS from 20 to 200 in scripts/run-bounded-pipeline.sh, for both profiles. The 3600 s step timeout is the backstop. This changed the configuration, so attempt 2 is reported as a separate run with its own manifest. The sample-v1 local run needed 6 rounds. Review 16 notes that 200 is a heuristic, not a proof.

**New limitation: no shortest-path evidence on real data.** All 4 benchmark path pairs in modules/spark/conf/bounded-dev-path-pairs.txt (uploaded under artifacts/spark-conf/c646e9f.../) name researchers from the committed DBLP sample: Zoe Ibanez, Soren Prove, Josiah Carberry, and others. None of them is in the real graph, so all 4 are endpoint-missing and no path or path-evidence row exists. Path finding was exercised only on sample-v1 (local run: 2 found, 2 disconnected). Shortest-path evidence on real data is deferred to Phase 16. It needs a real-data pairs file (owner: spark-engineer, which owns modules/spark/conf, or experiment-engineer for an experiment-only file under experiments/) and a part-b rerun, about USD 0.12 by the attempt-2 cost. That rerun needs its own manifest and the human's approval.

### B-real: elasticity on real data (dblp-real-10k, burst profile)

Configuration is identical in both attempts: profile burst (24 reducers, 8 export partitions, shuffle 48, cooldown 600 s), managed scaling core 2..3, NAT on, step timeout 1800 s, the same input-set manifest. Attempt 1 used jar 89e77b4; attempt 2 used jar ce6209f. `git diff --stat 89e77b4de751 ce6209f -- modules/ build.sbt project/` is empty, so the application code is the same. The only change in between, repair 6, touches the Spark k-core cap only.

**Attempt 2: COMPLETED; scale-out and scale-in observed** (run:v1:ee3721ae...515e). Plot: b-timeline-real-attempt2.svg.
- Cluster: j-0613572857OBPITBTXP, created 08:02:45Z, ready 08:07:37.711Z, ended 08:48:32Z; NormalizedInstanceHours 32.
- Steps (emr-list-steps.json):
  - dblp-jobs-1-6: 08:07:53Z to 08:12:05Z, **252.5 s**.
  - source-jobs-2-3-45-7: 08:12:54Z to 08:26:54.996Z, **840.1 s**.
  - burst-cooldown: 08:31:59.516Z to 08:42:01Z, **602.1 s**.
- Counters: identical to A-real on all 6 jobs. Launched reduces: 24 per job, 29 for exact-ids, 8 for graph-export.
- Discrepancy: deploy-engineer's report and the work order give 250.5 s for dblp-jobs-1-6. The committed list-steps file gives 252.5 s for attempt 2. 250.55 s is attempt 1's duration for the same step. This summary and the plots use the raw file.

Sources for the events below: instance-group samples in timeseries-instance-groups.txt (Z), and CloudWatch ContainerPending maximum in 5-minute buckets (cw-ContainerPending.json; -06:00 converted to UTC).

| Event | Instance-group evidence | Metric evidence |
|---|---|---|
| Resize churn | 08:10:20Z requested 3 / running 2 RESIZING; 08:12:18Z 2/2 RESIZING; 08:14:18Z 2/3 RESIZING; 08:16:43Z 3/3 RUNNING | ContainerPending max 21 (08:05 bucket), 70 (08:10), 70 (08:15) |
| **Scale-out, core 2 -> 3** | running 2 at 08:12:18Z, 3 at 08:14:18Z (derived mark). deploy-engineer reports the third core node created 08:10:44Z and **ready 08:12:49Z** (list-instances; that listing is not in the committed evidence, but the time lies inside the sampled interval) | pending containers > 0 in every bucket before and during it; max 378 in the 08:20 bucket |
| **Scale-in, core 3 -> 2** | step 2 ended 08:26:54.996Z; 08:30:07Z requested 2 / running 3 RESIZING; running 2 at 08:32:21Z (derived mark). deploy-engineer reports the node **removed 08:30:26Z** (list-instances, not committed; inside the sampled interval) | ContainerPending max 109 (08:25 bucket), then 0 from the 08:30 bucket on |

Verdict: one scale-out and one scale-in, each tied to metric evidence, in a single run on real data. Both scale events finished **before the cooldown step** began (08:31:59.516Z). Core never exceeded the cap of 3. Attempt 1's job-5 AM kill (exit 154) was **not reproduced**: job 5 (blocking-candidates) finished ok=true through the same 3 -> 2 -> 3 churn of the requested count. With one success and one failure, the attempt-1 failure looks intermittent, but two runs cannot establish a rate.

**Attempt 1: FAILED, kept as a negative result** (run:v1:6646ad4e...32bc). Plot: b-timeline-real-attempt1-failed.svg.
- Cluster: j-014973918AZT7KMB9UTL, ready 04:03:44.895Z, ended 04:16:34.507Z.
- Step 1 (dblp-jobs-1-6) COMPLETED in 250.6 s. Step 2 (source-jobs-2-3-45-7) FAILED at 04:14:39Z: source-normalize and exact-ids ok, blocking-candidates ok=false, graph-export not run.
- step2-syslog-redacted.txt: "Application application_..._0005 failed 2 times due to AM Container for appattempt_..._000002 exited with exitCode: 154" at 04:14:37Z.
- Scale-out was observed: requested 3 at 04:07:07Z; requested went 3 -> 2 -> 3 between 04:07:07Z and 04:12:24Z; running 3 by 04:11:09Z. ContainerPending max 21, 42, 70 in the 04:00, 04:05, 04:10 buckets.
- The instance group was RESIZING from 04:08:22Z to 04:12:24Z. Attributing the AM loss to the resize rests on that timing; no log names the cause.
- Scale-in NOT_OBSERVED: the cluster terminated, and the cooldown step never ran.

YARNMemoryAvailablePercentage and CoreNodesRunning were not captured for either B-real attempt: NOT_OBSERVED.

### F1 rerun (Scala 2.13 bootstrap): failed safely, with a nuance

Run:v1:2eb32689...f250 used the same invalid config object as F1, on the A-real inputs.
- The step FAILED after 24.5 s. The execution FAILED (PipelineStepFailed), and cluster j-01981993NW2ECEUOPZUU terminated (lifetime 477 s).
- Nothing was written: s3-ls-part-a-prefix.txt lists only the A-real Part A run.
- The AM stderr reads "configuration errors: MissingFileSchemaVersion(invalid-config-missing-graph-keys.conf)", then "Final app status: FAILED, exitCode: 13".

Nuance:
1. The run reached the ConfigLoader path, which original F1 never did: it died on the Scala 2.12 runtime first. ConfigLoader rejected the file before any SparkSession or output.
2. The rejection came from the loader's first check: the file has no schema version key. The rejection of the missing graph.* keys, which the file was designed to provoke, is still NOT_OBSERVED.
3. The PartAMain exit code 2 named in the plan is not visible as such; the AM reports exitCode 13.
4. The pipeline-failed alarm state was not captured for this run: NOT_OBSERVED.

F2 is NOT shown as a recovery. The A-real part-a success (03:07:40Z to 03:20:56Z) came before the F1 rerun (03:43:43Z), so no valid run followed the failure.

### D c3: 4th query-load level (fixture)

The human ran p15-d-query-load-c3-20261128T031023Z-252ff067a1ce from 03:10:23Z to 03:12:59Z. Status COMPLETED, command_exit 0, metrics EXPORTED. SHA256SUMS 8 of 8 OK. `query-load.sh --summarize | cmp`: REPRODUCED.

| Level | count | throughput_rps | throughput_2xx_rps | 2xx | 429 (share) | 5xx | transport | answered | 2xx p50 | 2xx p95 | 2xx p99 | 2xx max |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| c3 | 1548 | 12.900 | 2.000 | 240 | 1308 (0.8450) | 0 | 0 | 240 | 106.850 | 173.143 | 266.671 | 325.601 |

- **ECS task count.** This is the first task-count evidence for D. RunningTaskCount (Container Insights, on since plan 8) was 1 in every minute from 03:05 to 03:12. The describe-services capture (experiments/results/p15-d-ecs-taskcount-20261128T031018Z.txt) shows desired/running/pending 1/1/0 at 03:10:19Z before the run and at 03:13:02Z after it.
- **ALB.** RequestCount was 489 at 03:10 (a partial minute) and 782 at 03:11; Target 4XX was 407 and 662. That implies 82 and 120 2xx responses, the 2 req/s limit. TargetResponseTime p50 was about 0.75 ms and p99 about 4.1 ms. The export ends at 03:11, so the last minute is unpublished.
- **ECS utilization.** CPU at most 3.41 %, memory at most 22.97 %.
- **Comparability.** c3 ran a day after the other levels, at git_sha 252ff067. There is no change under modules/services, modules/rag, modules/core, docker/, or load-tests/query-load.sh since 8ae0b786. Plan 8 was applied in between, and whether the deployed image is the same is NOT_OBSERVED. c3 also overlapped the A-real spark-part-a cluster (an unrelated subsystem). Its 2xx p50 (106.9 ms) sits above c5's (95.3 ms). The four levels are therefore not a clean monotone curve, and the latency difference is not attributed.
- **Pattern across levels.** 2xx throughput plateaus at 2 req/s at all four levels, with 0 5xx.

### F3, F4, F3b (fixture API; human-run; sealed)

Every summary was re-derived byte for byte with the probes' --summarize, and SHA256SUMS checked OK.
- **F3** (03:17:13Z; task c6422cbb...): ALL_MATCH, 9 of 9 checks MATCH.
  - r1: 200 fresh (query qry-29a69c8f...).
  - r2: 200, Idempotent-Replayed true, same queryId and body.
  - r3 (same key, body B): 409 IDEMPOTENCY_CONFLICT.
- **F4** (03:18:01Z to 03:20:20Z): RECOVERED_STABLE. The human stopped the one API task; the old task was STOPPING at 03:19:02.013Z.
  - Client side: first non-200 at 03:19:05.784Z, first 200 again at 03:19:43.791Z. Downtime **38,007 ms** (upper bound 39,013 ms): 38 polls, all 503.
  - ECS: the replacement b9c5ead9... was created 03:19:04.733Z and started 03:19:43.142Z. Stop to new task started took 41,129 ms; new task started to the first 200 took 649 ms.
  - Desired count stayed 1, running ranged 0 to 1. ECS events: target deregistered 03:19:03Z, registered 03:19:41Z, steady state 03:19:50Z (p15-f-recovery-human-capture.txt).
- **F3b attempt 1** (03:43:26Z): FAILED, command_exit 2, "SCHOLARCHAIN_SMOKE_API_KEY is not set". No request was sent and all outputs are missing. The run is kept.
- **F3b attempt 2** (03:44:11Z; the replacement task): reused F3's key. Its r1 was **fresh**: a new queryId (qry-56b518dc...) and no replay header. r2 replayed it and r3 got 409, so the verdict is ALL_MATCH. The idempotency key store did not survive the task replacement: **it lives in memory, per task** (Records.scala:103-107), as the code predicts. It follows that a client retry with the same key after a task replacement is processed again, not replayed (shown here); behaviour with more than one task was not tested. This is a property of the design, observed, not a defect found here.

### Partial directories from the failed attempts (Phase 17 cleanup)

The failed attempts left partial output in the curated bucket. It is left in place: deleting it is a data-destruction action that only the human decides and runs (docs/agents.md section 8). It is assigned to the Phase 17 cleanup.
- Part-b attempt 1: bounded-smoke/spark/env=dev/part-b/run=run-v1-75e02c42... (part of the export).
- B-real attempt 1: bounded-smoke/hadoop/env=dev/run=run-v1-6646ad4e.../snapshot=dblp-2026-10-03-tcs-v1 (231 objects in s3-ls-hadoop-output.txt: dblp-extract 73, team-extract 73, source-normalize 60, exact-ids 25; no blocking-candidates or graph-export objects).

No later run reads them. Part-b attempt 2 got a new run ID because PartB.configFingerprint hashes kcoreMaxRounds (review 16), and B-real attempt 2 has its own run ID.

## A hadoop (attempt 5, COMPLETED; SYNTHETIC sample-v1)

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

## B (COMPLETED; elasticity shown; SYNTHETIC sample-v1)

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

## D: query load (COMPLETED, 3 levels on 2026-11-27; the 4th level, c3, is in the extension section above)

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

This is the single consolidated list for every Phase 15 result above, updated on 2026-11-28 after the extension runs. Items 17 to 23 are new.

1. **Fixture mode.** The runtime answers from the in-process LocalFixture (human decision, option A). D therefore measures no Neptune, S3 Vectors, Bedrock embedding, or LLM latency, and no DynamoDB throttling. The rows of the specification's D metric list that need aws mode (Neptune latency, DynamoDB throttles, vector-query latency, LLM latency) are not measured. C (embedding backlog), live E (retrieval modes), and F5 are NOT RUN in Phase 15. After the extension approval, the human decided not to build aws mode in Phase 15, because the application code it needs does not exist (docs/agent-runs/phase-15/ext-plan8-infra-engineer.md, "PART 0 inventory"). E is compared offline in Phase 16.
2. **One API task.** Dev runs one api task, and no ECS service scaling policy acted during D (c3: RunningTaskCount 1 throughout). D shows no ECS elasticity. The only demonstrated scale-out and scale-in is EMR managed scaling in B (sample-v1) and B-real attempt 2 (real data). F4 shows replacement of the one task, not scaling.
3. **The rate limiter dominates D.** One API key and a per-principal token bucket of 2 req/s with burst 10 cap 2xx throughput at about 2 req/s at every level (2.000, 2.000, 2.000, 2.008 at c1, c3, c5, c10). Most requests above that rate are 429s: 66 %, 85 %, 93 %, and 96 %. D measures the limiter and the fixture answer path, not service capacity. The levels are 1, 3, 5, and 10, not the specification's 1/10/50/100. c3 ran a day later than the others, after the plan-8 apply, so the four levels are not a single controlled series.
4. **Spark on EMR: blocked on the default runtime, working with the Scala 2.13 bootstrap.** F1 showed that the Scala 3 / 2.13 jar fails on the EMR 7.14 Scala 2.12 Spark runtime (NoSuchMethodError at PartA.scala:1220). With the Scala 2.13 bootstrap, spark-part-a and spark-part-b (attempt 2) completed on EMR on real data. The F1 rerun reached ConfigLoader, but the rejection came from the missing schema version, so the rejection of the missing graph.* keys is still NOT_OBSERVED. F2 is not shown as a recovery, because part-a ran before the F1 rerun.
5. **Small data.** The sample-v1 EMR runs (A attempt 5, F1, B) used 29,249 bytes (6 records in dblp-sample.xml); B's scale-out there came from the burst profile's 24 reducers, not from data volume. The real runs used dblp-real-10k: 9520 records and 4.9 MB, which produced 215511 candidates and a graph of 23150 researchers and 36594 edges. That is still a bounded extract, not the full corpus. In B-real, both the burst profile and real data were present, so the scale-out is not attributed to data volume alone. A-real (default profile, same data) did not scale out.
6. **No B0 control.** The B0 null-control run (default profile, NAT on) was not run (human decision). A attempt 5 is an informal default-profile comparison with NAT on, but it ran at a different time and is not a control. B's scale event is therefore attributed to the burst profile by design and by the counters, not by a controlled comparison.
7. **Container Insights was off for c1, c5, and c10.** At commit c0a35cf the ECS cluster had containerInsights disabled, so those levels have no RunningTaskCount series and no describe-services lines. Plan 8 turned it on: c3 has RunningTaskCount (1 throughout) and before and after describe-services captures (1/1/0). F4 has ECS samples every 10 s.
8. **Local Spark has no manifest.** The Part A and Part B results (run:v1:8dd5584e...b73c, run:v1:e780f2ff...ec07) came from local mode (Spark local[4], Windows 11). They were run by the human without an experiment manifest and without UTC start and end times. They are a different configuration from EMR and are reported separately, not as Experiment A.
9. **Client latency comes from a Windows host.** D latency was measured by curl, forked from bash workers on the human's Windows machine, over the internet to us-east-1. It includes the network path and client-side contention. Server-side ALB TargetResponseTime mixes in the 429s, so the source of the 2xx tail growth (509 ms p99 at c10) cannot be isolated. Each level's 2xx p99 rests on its top 3 samples. The client clock offset (about 0.4 to 0.5 s) is inferred from per-minute counts, not measured.
10. **Costs are estimates.** Every cost is an estimate from unit prices: m5.xlarge about USD 0.24 per node-hour with the EMR uplift, and NAT about USD 0.05 per hour. None is checked against billing or Cost Explorer. D's cost was not measured. The extension's running figure of about USD 4.0 of 12 is the orchestrator's. The itemized estimate here is about 2.7 at 2026-11-28T20:57Z, and the difference is not itemized by any evidence. NAT is still on and adds about USD 1.2 per day. By the human's decision (docs/agent-runs/phase-15/human-gate.md, entry "Phase 15 NAT decision (2026-11-28)"), the NAT gateway stays on until the Phase 16 real-data part-b rerun completes. It is then turned off in one plan cycle that also carries the review-16 comment fix. Container Insights stays on until then. No date is set, so the NAT cost keeps growing until that plan cycle.
11. **Task and shuffle counters (corrected).** Launched map and reduce counts and Hadoop reduce shuffle bytes are in the pipeline stdout of every hadoop run. The earlier claim that they were not captured was wrong (see "Correction" above). The steps figures now plot launched counts, and the .tsv lists shuffle bytes. Still not captured: per-task timings, the YARN container timeline, and Spark event logs. The Spark stages print only stage totals: Part A shuffle read 270,761,048 B and write 324,679,195 B; Part B attempt 2 read 248,772,727 B and wrote 241,865,000 B, with 0 disk spill in both. The step logs sit in the KMS-encrypted log bucket that the read-only profile cannot decrypt.
12. **Coarse metric resolution.** The classic EMR CloudWatch metrics are 5-minute buckets. The instance-group samples are 71 to 214 s apart for B (sample-v1) and 118 to 210 s apart for B-real attempt 2. Each scaling edge is known only to within one poll or bucket. The second-level node times (08:12:49Z ready, 08:30:26Z removed) come from deploy-engineer's list-instances reads, which are not committed (item 21).
13. **One run per configuration.** No configuration was repeated to measure spread, so no confidence interval is reported. B-real ran twice in the same configuration, and the two attempts had different outcomes (one AM failure, one success). That shows the failure is not deterministic, but two runs give no rate. A's attempts 1-4 failed before any job ran and contribute no performance data.
14. **Run IDs were filled after the runs.** By orchestrator decision, pipeline run IDs and metrics windows were copied from the records after each run instead of being pre-registered. This includes every extension EMR run. No run-experiment.sh metrics collection was made for any EMR run, so their raw evidence is deploy-engineer's read-only captures. For B-real that means only cw-ContainerPending.json: YARN memory and CoreNodesRunning were not captured.
15. **Gaps in the D metric exports.** The c10 export ends before its last measured minute (07:13), so about 55 s of c10 have no ALB or ECS datapoints. The c3 export ends at 03:11, so its 03:12 minute (about the last 54 s of the window) has no ALB or ECS datapoints. RunningTaskCount does cover 03:12.
16. **F covers less than the specification.**
    - F1 (original) failed on the runtime mismatch. The F1 rerun failed on the config's missing schema version, not on the missing graph.* keys it was built to test.
    - F2 is not shown as a recovery.
    - F3 (idempotency) and F4 (task stop and recovery, 38.0 s client downtime) ran and matched their code-based expectations.
    - F3b shows that the in-memory key store is per task and does not survive a replacement (Records.scala:103-107). F3b's first attempt failed before sending anything (key unset) and is kept.
    - Retry and dead-letter (F5) is NOT RUN in Phase 15, because no SQS adapter or worker exists to consume a poison message (same inventory as item 1).
17. **No shortest-path evidence on real data.** All 4 benchmark path pairs (modules/spark/conf/bounded-dev-path-pairs.txt) name sample-data researchers, so all 4 are endpoint-missing on the real graph, with 0 paths and 0 path-evidence rows. Real-data path evidence is deferred to Phase 16. It needs a real-data pairs file and a part-b rerun (about USD 0.12) under its own manifest and approval.
18. **The k-core cap of 200 is a heuristic.** The real graph needed 44 rounds (maximum coreness 12). Review 16 notes that 200 is not a proof: a graph with many more distinct coreness values or longer cascades could exceed it. The 3600 s step timeout is the backstop.
19. **Partial output from failed attempts remains.** Part-b attempt 1 and B-real attempt 1 left partial directories in the curated bucket. They are left for the Phase 17 cleanup, which only the human runs.
20. **The B-real attempt-1 cause is attributed, not proven.** The log shows job 5's AM exited with code 154, twice. Linking that to the managed-scaling resize rests on timing (the group was RESIZING), not on a logged reason.
21. **Some reported times are not in the committed raw files.** Node-level times from deploy-engineer's list-instances reads (third node created 08:10:44Z, ready 08:12:49Z, removed 08:30:26Z, all nodes ended 08:47:30Z) are not in the B-real evidence directory. The committed instance-group samples bound them, and the plots use only the samples.
22. **One report value disagrees with the raw file.** B-real attempt 2's dblp-jobs-1-6 lasted 252.5 s by emr-list-steps.json, against 250.5 s in deploy-engineer's report and the work order; 250.55 s is attempt 1's value. This summary uses the raw file.
23. **Missing run reports.** No deploy-engineer report exists in docs/agent-runs/phase-15/ for part-a, part-b attempt 1, the F1 rerun, or B-real attempt 1, and no human report exists for D c3, F3, F3b, or F4. Those results rest on the records, the evidence directories, the sealed runs, and the commit messages alone.
