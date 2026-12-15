# ScholarChain demonstration script

Owner: documentation-engineer. Written 2026-11-29 (UTC) at HEAD `8c101ef`. It covers the 22 items of
the specification's
["Demonstration requirements"](project-description.md#demonstration-requirements), in order, sized for
a 15 to 20 minute recording.

Each item has a status:

- **live**: the presenter runs it during the recording. "Replayed" means documentation-engineer ran
  the same command on 2026-11-29 and saw the stated output.
- **recorded evidence**: the system did this earlier. The presenter opens the committed record. The
  specification says the demo must not rely *only* on prerecorded screenshots. These are committed
  run records, not screenshots, and each is said aloud to be a record.
- **not available**: the system cannot show this. The presenter says so, shows what exists, and names
  the reason.

Rules for the recording: run everything from the repository root in Git Bash. Never show a secret, an
API key, the 12-digit account ID, or `dev.tfvars`. Set `BASE` to the dev ALB URL (from
`terraform output -json runtime`, field `alb_base_url`, run by the human) and keep the key in a file
(`KEYFILE`) that never appears on screen.

Before recording:

1. Start `sbt check` in a second terminal (about 6 minutes on the reference machine: 370 s on
   2026-11-29). Item 7 shows its result.
2. Confirm the dev deployment is still up: `curl -s "$BASE/healthz"`. If it has been cleaned up, items
   14 and 15 become recorded evidence (the Phase 17 smoke record). The dev environment was cleaned up
   on 2026-12-15 ([after-cleanup inventory](agent-runs/phase-17/inventory-after-cleanup-dev.txt)), so
   from that date the `$BASE` calls (items 14 and 15), the optional `scripts/plan.sh dev` (item 18), and
   the dashboard (item 19; the inventory lists 0 dashboards) cannot be shown live.

## Timing plan (about 18 minutes)

| Block | Items | Minutes |
|---|---|---|
| Factory and gates | 1-7 | 5 |
| Data and pipeline | 8-10 | 3 |
| Stores (honest gaps) | 11-13 | 2 |
| Runtime API | 14-16 | 3 |
| Reproduction, infrastructure, elasticity, failure, cleanup | 17-22 | 5 |

## Items

### 1. Private repository structure

- Show: the top-level layout and the phase-by-phase history.
- Command: `ls` then `git log --oneline | head -20` and `git ls-files | wc -l`.
- Evidence: the repository itself; accepted commits in `docs/agent-runs/phase-NN/commit.txt`.
- Status: live. The repository URL and final tag are placeholders in the README (filled by the human).

### 2. Agent ownership map

- Show: one writer per path, and the authority matrix.
- File: [docs/agents.md](agents.md) section 4 ("Ownership map") and section 2.
- Status: live (file).

### 3. At least one agent role file

- Show: frontmatter (`tools:` fence), owned paths, procedure, report contract.
- File: `.claude/agents/hadoop-engineer.md` (or any file in `.claude/agents/`; 18 agents).
- Status: live (file).

### 4. A dangerous-command hook safely blocking a probe

- Show: `guard-dangerous.sh` refusing `terraform destroy`, and allowing `git status`. The probe feeds
  the hook a hook-input JSON. The hook only reads the text, and the destroy command is never executed.
- Command (human terminal, outside Claude Code):

  ```bash
  mkdir -p /tmp/sc-demo
  printf '%s\n' '{"session_id":"demo","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"terraform -chdir=infra/terraform/envs/dev destroy -auto-approve"}}' > /tmp/sc-demo/probe-destroy.json
  bash .claude/hooks/guard-dangerous.sh < /tmp/sc-demo/probe-destroy.json; echo "exit=$?"
  ```

- Expected output (replayed 2026-11-29 with the same JSON):
  `BLOCKED by guard-dangerous: 'terraform apply' and 'terraform destroy' are denied for every agent (floor invariant). ...`
  then `exit=2`. The same hook with `{"tool_input":{"command":"git status"}}` printed nothing and exited 0.
- Optional live variant: inside Claude Code, ask the orchestrator to run that terraform command. The
  PreToolUse hook blocks it before execution. Not replayed by documentation-engineer.
- Evidence: `.claude/hooks/guard-dangerous.sh`; probe rounds in `docs/agent-runs/phase-03/`.
- Status: live (replayed).

### 5. A test-stop hook or equivalent deterministic gate

- Show: the Stop and SubagentStop hook, and the marker that only `sbt check` writes.
- Files: `.claude/hooks/verify-tests-ran.sh` (header: blocks the stop with exit 2 when Scala or JVM
  build sources changed after the marker), its wiring in `.claude/settings.json`, and
  `cat .claude/.last-test-run`. After the 2026-11-29 replay of `sbt check` it read
  `sbt check: all tests passed at 2026-11-29T09:17:33.614006700Z`.
- Status: live (files). The blocking path itself is not triggered on camera. It needs a changed Scala
  source with a stale marker.

### 6. A phase report and repair record

- Show: a finding, its repair, the re-review, and the human acceptance.
- Files: [docs/agent-runs/phase-15/review-16.md](agent-runs/phase-15/review-16.md) and
  [repair-06-infra-engineer.md](agent-runs/phase-15/repair-06-infra-engineer.md) (k-core round cap 20
  to 200 after the real-data Part B failure), then
  [docs/agent-runs/phase-15/human-gate.md](agent-runs/phase-15/human-gate.md).
- Status: recorded evidence.

### 7. A clean `sbt check` result

- Show: the end of the `sbt check` run started before recording.
- Command: `sbt check`.
- Replayed 2026-11-29 in the working tree at `8c101ef`: exit 0; 8 test summaries,
  160 + 73 + 70 + 93 + 63 + 191 + 83 + 60 = 793 tests, 0 failed, 0 errors, 2 skipped;
  `[success] Total time: 370 s`.
- Expected at commit `4d50bb1` or later: 805 tests, 0 failed, 2 skipped (12 tests added in
  `4d50bb1`; not replayed by documentation-engineer,
  [README, test totals at 4d50bb1](../README.md#test-totals-at-commit-4d50bb1)).
- Clean checkout (recorded evidence): the human ran `sbt -batch clean check` in a clean clone at
  `ca15304`: `[success]` in 492 s, 793 tests, 791 passed, 2 skipped, 0 failed, 0 errors
  ([clean-checkout-check.md](agent-runs/phase-17/clean-checkout-check.md)).
- Status: live (replayed in the working tree).

### 8. A dataset manifest and actual source samples

- Show: the manifest (licenses, snapshots, input sets), the samples, and their checks.
- Files: [datasets/dataset-manifest.yaml](../datasets/dataset-manifest.yaml) (sample policy at line 33:
  the committed samples are synthetic CC0 records), `datasets/samples/`,
  [datasets/input-sets/dblp-real-10k.tsv](../datasets/input-sets/dblp-real-10k.tsv) (the real DBLP input set).
- Commands: `bash datasets/scripts/validate-datasets.sh` (replayed: `RESULT PASS passed=382 failed=0 warnings=7`)
  and `bash datasets/scripts/record-sample-checksums.sh --check` (replayed: `result=ok files=7`).
- Say plainly: the real data is a 9520-record DBLP extract. The OpenAlex, Crossref, arXiv, and
  OpenCitations inputs in every EMR run were the synthetic committed samples.
- Status: live (replayed).

### 9. Hadoop job execution evidence and counters

- Show: the real-data EMR Hadoop run, its steps, and its counters.
- Files: [reports/deployments/phase-15/A-real-hadoop-attempt1.record](../reports/deployments/phase-15/A-real-hadoop-attempt1.record),
  `A-real-hadoop-attempt1-evidence/pipeline-stdout-redacted.log` (COUNTERS lines) and `emr-list-steps.json`.
- Points (from [results-summary](../experiments/phase-15/results-summary.md#a-real-end-to-end-on-emr-on-real-dblp-data-dblp-real-10k)):
  9520 DBLP records in, 9520 accepted, 0 rejected; 37436 coauthor pairs; 215511 candidate pairs;
  steps 76.6 s and 200.1 s.
- Status: recorded evidence (EMR run of 2026-11-28; no new EMR run in Phase 17 by human decision).

### 10. Spark job execution evidence and graph outputs

- Show: Part A and Part B on EMR (Scala 2.13 bootstrap), graph counts, invariants, and real-data paths.
- Files: `reports/deployments/phase-15/A-real-spark-part-a-attempt1-evidence/am-stdout-PART-lines-redacted.txt`,
  `A-real-spark-part-b-attempt2-evidence/` (and `s3-ls-part-b-output.txt`), and the Phase 16 rerun
  [P16-spark-part-b-real-pairs.record](../reports/deployments/phase-16/P16-spark-part-b-real-pairs.record).
- Points: 23150 researchers, 36594 coauthor edges, 5209 components, k-core 44 rounds (maximum coreness
  12), invariants pass; real-data paths found 4, beyond depth 1, disconnected 2, endpoint missing 1
  ([evaluation.md section 2](evaluation.md#2-graph-correctness)).
- Status: recorded evidence.

### 11. Neptune graph query

- Show what exists: the bulk-load file writer `modules/storage/.../storage/graph/NeptuneBulkLoad.scala`,
  the Neptune Terraform module `infra/terraform/modules/neptune/`, and
  [inventory section 4](agent-runs/phase-17/inventory-before-cleanup-dev.txt) ("DB clusters: 0").
- Say plainly: no Neptune cluster was created (`enable_neptune` off), no graph was loaded, and the
  services compose `UnavailableGraphStore` in `aws` mode. No Neptune query was ever run.
- Status: **not available**. This misses minimum acceptance criterion 5.

### 12. DynamoDB run or query record

- Show what exists: the five tables in
  [inventory section 5](agent-runs/phase-17/inventory-before-cleanup-dev.txt) (all ACTIVE, deletion
  protection on, item-count estimate 0) and the adapter `modules/storage/.../storage/kv/DynamoDbKeyValueStore.scala`.
- Say plainly: the runtime ran in fixture mode, which reads and writes no data store. Query and
  idempotency records live in memory in the api task. No run or query record exists in DynamoDB.
- Status: **not available** (tables exist and are empty).

### 13. S3 Vectors query returning source pointers

- Show what exists: the vector bucket and 5 indexes (inventory section 6), the adapter
  `modules/storage/.../storage/vectors/S3VectorsStore.scala`, and the offline retrieval benchmark
  ([evaluation.md section 3](evaluation.md#3-retrieval): fixture only, n=12, fake embedder).
- Say plainly: no embedding was generated and no vector was written or queried. Embedding ingestion
  is not automated, no Bedrock embedder exists, and experiment C was NOT RUN.
- Status: **not available**. This misses minimum acceptance criterion 7.

### 14. A complete user query through the API

- Command:

  ```bash
  curl -s -X POST "$BASE/v1/query" -H "Authorization: Bearer $(cat "$KEYFILE")" \
    -H "Content-Type: application/json" -H "Idempotency-Key: demo-$(date +%s)" \
    --data '{"question": "Who are the coauthors of Alice Adams?", "mode": "synchronous", "retrieval": {"graphLimit": 5, "maxPathDepth": 2, "vectorLimit": 5}}'
  ```

  Do not use `-v`, which would print the Authorization header.
- Expected, from the Phase 17 smoke test: 200, status ANSWERED, "Alice Adams coauthored with Bob
  Brown", with claim evidence IDs.
- Evidence: [reports/deployments/phase-17/smoke-record-dev.md](../reports/deployments/phase-17/smoke-record-dev.md)
  (9 of 9 checks PASS, `RESULT status=PASSED`, deployed commit `0c82710`).
- Say plainly: the answer comes from the synthetic `LocalFixture` (7 researchers) through the template
  synthesizer, not from the real graph or an LLM.
- Status: live if the deployment is up (not replayed by documentation-engineer, which holds no key);
  otherwise recorded evidence.

### 15. Evidence and explain endpoints for the answer

- Commands: `curl -s -H "Authorization: Bearer $(cat "$KEYFILE")" "$BASE/v1/evidence/<evidenceId>"`,
  `.../v1/queries/<queryId>/evidence`, and `.../v1/explain/<queryId>`.
- Expected, from the Phase 17 record: evidence 200; query evidence 200 with 3 graph items and sha256
  content hashes ([query-evidence-redacted.json](../reports/deployments/phase-17/query-evidence-redacted.json));
  **explain 403 FORBIDDEN** with the smoke key
  ([explain-redacted.json](../reports/deployments/phase-17/explain-redacted.json)). The route requires
  scope `query:read`, and the smoke key holds `query:write` and `evidence:read` only. This is intended
  authorization, not a defect.
- A 200 explain response needs a key with `query:read`. That is a change to the API-key secret: a
  security change that only the human decides. Without it, explain cannot be shown returning content.
- Status: evidence live or recorded; explain **content not available** (403 shown instead).

### 16. Claim verification behavior, including one unsupported claim test

- Show: the test that makes a fabricated evidence ID UNSUPPORTED and keeps it out of the answer.
- File: `tests/contracts/src/test/scala/edu/uic/cs441/scholarchain/tests/adversarial/RagGroundingSuite.scala`
  (line 26, "a fabricated evidence ID makes the claim UNSUPPORTED and keeps it out of the answer").
- Command: `sbt "contractTests/testOnly *RagGroundingSuite"`. Replayed 2026-11-29 as
  `sbt -batch "contractTests/testOnly *RagGroundingSuite"`: `Passed: Total 16, Failed 0, Errors 0`,
  exit 0.
- Frozen evidence: [raw/g4-rag-benchmark-sbt.txt](../experiments/phase-16/eval/raw/g4-rag-benchmark-sbt.txt)
  (RagGroundingSuite 16/16, PromptInjectionSuite 7/7, GraphRagBenchmarkSuite 23/23).
- Status: live.

### 17. Reproduction scripts, agent replay instructions, and a clean-checkout bounded run

- Show: `ls scripts/`; the README section ["Reproducing the agentic workflow"](../README.md#reproducing-the-agentic-workflow).
- Bounded run: the last bounded EMR run was the Phase 16 Part B rerun at the then-HEAD `dbaecd3`
  (COMPLETED 2026-11-29T00:25:01Z to 00:37:27Z,
  [record](../reports/deployments/phase-16/P16-spark-part-b-real-pairs.record)). By the Phase 17 human
  decision there is no new EMR run, so the bounded run is not repeated from a clean checkout on camera.
- Status: scripts and instructions live; bounded run recorded evidence.

### 18. Terraform plan or deployed-resource evidence

- Show: the final plan "No changes" and the inventory.
- Files: [step 2 report](agent-runs/phase-17/step2-final-infra-infra-engineer.md) (plan sha256
  `abca61af00f11ce6bbf5227bb7692eae33a8196f47c30c4217d38dbadd3cee86`, 0 add / 0 change / 0 destroy),
  [checkov-phase17.txt](agent-runs/phase-17/checkov-phase17.txt) (594 passed, 0 failed, 48 skipped).
- Optional live: `bash scripts/plan.sh dev` with the read-only profile (infra-engineer or the human; it
  takes minutes). Do not show the plan file: it holds variable values in plaintext.
- Status: recorded evidence (optionally live).

### 19. CloudWatch elasticity dashboard

- Show: the dashboard `scholarchain-dev-overview` (defined in `infra/terraform/modules/observability/main.tf:409-410`;
  widgets for EMR, States, SQS, DynamoDB, ECS, ALB, Neptune) in the console, read-only.
- Caveats: no EMR cluster runs now, so the EMR widgets show only past data, at 5-minute resolution.
  Container Insights was turned off by the Phase 16 NAT-off plan. The dashboard's presence follows from
  the "No changes" plan; it is not listed in the inventory file.
- Status: live console (not replayed by documentation-engineer); recorded metrics in
  `reports/deployments/phase-15/B-hadoop-burst-real-attempt2-evidence/cw-ContainerPending.json`.

### 20. Scale-out and scale-in evidence

- Show: [b-timeline-real-attempt2.svg](../experiments/phase-15/plots/b-timeline-real-attempt2.svg)
  and `timeseries-instance-groups.txt` in the B-real attempt 2 evidence.
- Points: core 2 to 3 (running 3 at 08:14:18Z) and 3 to 2 (running 2 at 08:32:21Z) on real data,
  each tied to ContainerPending; scale-out delay bound [138, 558] s
  ([evaluation.md section 5](evaluation.md#5-performance-and-elasticity)). Plots regenerate byte for
  byte: `bash experiments/phase-15/tools/make-plots.sh --check` (replayed: `RESULT status=REPRODUCED`).
- Say plainly: this is EMR managed scaling. ECS service scaling was not shown (one api task).
- Status: recorded evidence (plot check live).

### 21. One failure and recovery example

- Show: F4, the API task stop. Client downtime 38.0 s (38 polls, all 503), replacement task started,
  RECOVERED_STABLE.
- Files: [experiments/results/p15-f-recovery-task-stop/](../experiments/results/p15-f-recovery-task-stop/)
  (sealed), [p15-f-recovery-human-capture.txt](../experiments/results/p15-f-recovery-human-capture.txt).
- Alternative: Part B attempt 1 FAILED (k-core cap 20), then repair 6 and attempt 2 COMPLETED (item 6).
- Status: recorded evidence.

### 22. Cleanup or resource inventory evidence

- Show: the inventory before cleanup and the cleanup dry run.
- Files: [inventory-before-cleanup-dev.txt](agent-runs/phase-17/inventory-before-cleanup-dev.txt),
  [cleanup-dryrun-dev.log](agent-runs/phase-17/cleanup-dryrun-dev.log) (last line:
  `RESULT mode=list nothing deleted`).
- Then show the inventory after cleanup:
  [inventory-after-cleanup-dev.txt](agent-runs/phase-17/inventory-after-cleanup-dev.txt)
  (infra-engineer, read-only, 2026-12-15). Its summary: no project resource is still running or billed
  in any service queried directly or in any of the 17 enabled regions.
- Say plainly: grading finished, and the human ran the real cleanup on 2026-12-15, outside Claude Code.
  No evidence archive was made first. What remains (KMS key and secret in their deletion windows, an
  empty log group, non-billed history records, and items outside project Terraform) is listed in
  [runbook section 6](runbook.md#6-cleanup).
- Status: recorded evidence (before and after).
