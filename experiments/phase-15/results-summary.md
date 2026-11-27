# Phase 15 experiment results summary

Owner: experiment-engineer. Written 2026-11-26 from the committed run reports and deployment records; no value below was measured by experiment-engineer itself. All times UTC. All costs are ESTIMATES (not checked against billing). Account IDs are omitted.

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
| D | PENDING HUMAN RUN | none yet | none yet | load-tests/query-load.sh; commands below | bound 0.50 |
| E | NOT RUN (fixture runtime) | none | none | experiments/phase-15/E-not-run.yaml | 0 |
| E9 real-DBLP extract and second run | NOT RUN (cut by the human for time) | none | none | none | 0 |
| NAT window | on 2026-11-26T01:58:55Z (NAT CreateTime); off 2026-11-27 between 04:19:42Z and 04:26:32Z | n/a | about 26.4 h | docs/agent-runs/phase-15/plan-infra-engineer.md, plans 6 and 7 | about 1.30 |

Phase total (estimated): about USD 2.33 to 2.36 against the USD 8.00 phase bound. The range exists because B's 0.52 includes about 0.03 of NAT that is also inside the NAT window's 1.30. Every experiment stayed inside its own bound. B stays inside its 3.00 bound even if the whole NAT window is charged to it.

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

## D: pending human run (load generator ready)

The human runs D in Git Bash outside Claude, because agents cannot reference the smoke API key variable. First commit load-tests/query-load.sh, load-tests/fixtures/query-load-selftest/, and these experiments/ edits, so that run-experiment.sh accepts the entrypoint and sees a clean tree.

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
