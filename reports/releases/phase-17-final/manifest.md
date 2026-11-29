# ScholarChain release manifest: phase-17-final (dev)

- Author: deploy-engineer. Written 2026-11-29T08:51Z (UTC) from repository state at HEAD and from
  read-only AWS calls (profile scholarchain-readonly). No deployment, rollback, pipeline, or
  Terraform action was taken to produce it.
- Account: ending 9340 (the 12-digit ID is never written; bucket names appear as `<account>`).
  Region: us-east-1. Environment: dev (the only approved environment, docs/agents.md section 7).
- Status values: VERIFIED (observed by this agent now), CITED (taken from a committed record that
  this agent read but did not re-observe), NOT_VERIFIED (with reason).

## 1. Commit identity

| Field | Value | Status |
|---|---|---|
| Repository HEAD at writing | `9124aca11d3f81db78184e902c68ea61d9baa6fd` ("Phase 17: step 2 ..."), `git status --porcelain` empty | VERIFIED |
| Final tag | Not created by this agent. The final tag may point to a later docs-only commit (Phase 17 documentation, smoke record, this manifest) | n/a |
| Deployed runtime commit | `0c827107c5a0d8271619b013f81e5e9fa47b896a` (Phase 14). The running image is built from this commit, not from HEAD | VERIFIED (section 2) |
| Code drift, deployed commit to HEAD | `git diff --stat 0c82710 HEAD -- modules build.sbt project docker prompts`: 11 files, all under `modules/spark/**` (PartB, PathPairSelection, conf files, tests) and `modules/rag` (new `rag/eval/RankingMetrics.scala`, benchmark tests and resource). Nothing under `modules/services`, `modules/core`, `modules/storage`, `docker`, `build.sbt`, `project`, or `prompts`. Whether the services image would differ if rebuilt at HEAD: NOT_VERIFIED (no rebuild; the new rag file is evaluation code, not confirmed unreachable from the runtime) | VERIFIED (diff) |
| Code drift, Phase 16 accepted commit to HEAD | `git diff --stat 1bb4dcf HEAD -- modules build.sbt project tests docker prompts`: empty | VERIFIED |

## 2. Deployed image digest and ECS task-definition revisions (read 2026-11-29T08:50Z)

| Item | Value | Evidence |
|---|---|---|
| Image | `<account>.dkr.ecr.us-east-1.amazonaws.com/scholarchain-dev-services:0c827107c5a0d8271619b013f81e5e9fa47b896a` | `aws ecs describe-task-definition` api:2 and worker:2 |
| Image digest (OCI index) | `sha256:12049aababb263f53bffaae3eaa7d271cae18a15ce3c85fe7a94d2bfd8db94a2`, pushed 2026-11-24T19:55:12-06:00 | `aws ecr describe-images` (tag to digest); running task container `imageDigest` is identical |
| Bootstrap image (Terraform base revision :1) | tag `ef95a6b5d14a3e911420c5b37112d7a73a2eaf37`, digest `sha256:b317ca1a39634ca114b73daa47d4b97057bbed4f1ee50885ea2a7c207482b6a9` | `aws ecr describe-images` |
| api service | `scholarchain-dev-api`, task definition `scholarchain-dev-api:2` (registered 2026-11-24T19:55:18-06:00), ACTIVE, desired 1, running 1, pending 0, one PRIMARY deployment, rollout COMPLETED, failedTasks 0 | `aws ecs describe-services` |
| api running task | `b9c5ead981f74e26a85fe7a9a29edbc4`, RUNNING, started 2026-11-27T21:19:43-06:00 (the replacement after the Phase 15 F recovery task stop) | `aws ecs list-tasks`, `describe-tasks` |
| worker service | `scholarchain-dev-worker`, task definition `scholarchain-dev-worker:2` (registered 2026-11-24T19:55:21-06:00), same image tag, desired 0, running 0, rollout COMPLETED | `aws ecs describe-services`, `describe-task-definition` |
| Runtime mode | `fixture`, release run `run:v1:079cb5d32f20d399305c3f95b3c7030611f398011b92347effe139561078f7fc`, 7 researchers, 1 API key | `service.started` event in log stream `api/api/b9c5ead981f74e26a85fe7a9a29edbc4`, ts 2026-11-28T03:19:34Z |
| Alarms | 0 metric alarms and 0 composite alarms in ALARM (account and Region) at 2026-11-29T08:51Z | `aws cloudwatch describe-alarms --state-value ALARM` |
| Services jar in package manifests | `scholarchain-services-*.jar` sha256 `7dcf9cace114433b66941e003d6ed7e6a5294964ad2a2390fbfe48d81af55758` (identical at ce6209f and dbaecd3). No package manifest exists for 0c82710 (deploy.sh built that image), so the jar inside the deployed image is NOT_VERIFIED against it | section 7 |

## 3. Terraform plan

| Field | Value | Status |
|---|---|---|
| Final plan | `dev-1a165591d679-20261129T060416Z.tfplan`, sha256 `abca61af00f11ce6bbf5227bb7692eae33a8196f47c30c4217d38dbadd3cee86`, "No changes" | CITED: `docs/agent-runs/phase-17/step2-final-infra-infra-engineer.md`, accepted in `docs/agent-runs/phase-17/human-gate.md` |
| Plan file bytes | Not re-hashed by this agent (plan files are infra-engineer artifacts outside this agent's read scope) | NOT_VERIFIED (cited only) |
| Last approved deploy plan (runtime) | sha256 `8ce269bf42fb54f925bef35a5c990ac2529ea4d7e85ec320f8343089b9fa3668` (Phase 14, `dev-ef95a6b5d14a-20261124T074204Z.tfplan`) | CITED: `reports/deployments/2026-11-24-dev-phase-14.md` |
| Security scan | checkov 3.4.11: 594 passed, 0 failed, 48 skipped; `docs/agent-runs/phase-17/checkov-phase17.txt` sha256 `db27afbc82d2eb8cb8b815b7e3d7360df13916315ce1a02cc5acd63b4a3e4115` | file hash VERIFIED; counts CITED (human gate) |
| Inventory before cleanup | `docs/agent-runs/phase-17/inventory-before-cleanup-dev.txt` sha256 `5dc18353340082ad2e338fa1080a57b0c580d80d3fedef114b71f631ace8beee` | VERIFIED (hash) |

## 4. Dataset snapshots

| Snapshot / input set | Manifest and checksums | Status |
|---|---|---|
| `sample-v1` (snapshot `sample-manifest-v1`): committed samples for dblp, openalex, crossref, opencitations, arxiv | `datasets/samples/SHA256SUMS` sha256 `05517c80b66ad3454c2c2b93ddff1c9bab7c4980a0950b756252d9a21b560ad2`; `bash datasets/scripts/record-sample-checksums.sh --check`: `result=ok files=7` | VERIFIED |
| Dataset manifest | `datasets/dataset-manifest.yaml` sha256 `bc51f27dcfeb307c9f6a869e59d9b729c9f82b8448a6a72733d451564bc01986` | VERIFIED |
| `dblp-real-10k` (snapshot `dblp-2026-10-03-tcs-v1`), extract of dblp release 2026-10-03 (upstream md5 `cbd329100ea1bbb2873fa2f6d414ea00`, CC0-1.0), venues per prefixes file, years 2015-2025 | input-set manifest `datasets/input-sets/dblp-real-10k.tsv` sha256 `badab59a9007e43f89be757dd6abaf87f88507cfdec32c06eddce0dde735ae73`; prefixes `datasets/input-sets/dblp-real-10k.prefixes.txt` sha256 `c028f56b9f4872125bd9ecb655b6874b1da9782523227b9aac784dccd82fa063` | VERIFIED (hashes) |
| dblp-real-10k extract XML (not committed, in the sample mirror) | `dblp-2026-10-03-tcs-2015-2025.xml`, 4857690 bytes, sha256 `ba67e57687e11ded4f603e0b7470b9a543d49ff3835d0ba5d89ccd4211842111` | CITED (dataset-manifest.yaml); the bytes were not re-hashed |
| Runtime fixture | `fixture-localfixture` (synthetic LocalFixture, 7 researchers); not a dataset snapshot | VERIFIED (service.started) |

Hashes are over the working-tree bytes at HEAD with a clean tree.

## 5. Pipeline and experiment run IDs

Pipeline runs (records under `reports/deployments/phase-15/` and `phase-16/`; status CITED from the records):

| Run | Status | Run ID | Commit / jar | Snapshot |
|---|---|---|---|---|
| A-real Hadoop (attempt 1) | COMPLETED | `run:v1:085b7b1fb54dbcef386f081d1e5c55f9f172810d1a7c4099d49d51acbb4773db` | 89e77b4 / 89e77b4 | dblp-2026-10-03-tcs-v1 |
| A-real ER run (Part A input) | n/a | `run-v1-80a770994658467e8bc253ce69a7540978d5076dd48e9b53bb7bff6117e7f8e0` (S3 prefix) | | |
| A-real Spark Part A (attempt 1) | COMPLETED | `run:v1:fba48062f9f26837e3f92b537365ed949c9ce3add26219b31d31460db35577db`; graph output prefix `part-a/run=run-v1-85b2b088c3a7fa40c10582b4a62a8256055640768054ef24fbab5b00a8b547aa` (Part B input) | 252ff06 / 89e77b4 | dblp-2026-10-03-tcs-v1 |
| A-real Spark Part B (attempt 1) | FAILED | `run:v1:e2a6447d496104696dbb6b5fca292d27ad961f7d91ac4adbc8da98a6b4116d2c` | ec407ab / 89e77b4 | dblp-2026-10-03-tcs-v1 |
| A-real Spark Part B (attempt 2) | COMPLETED | `run:v1:a952896ae1030804aaf2256c0096807ec2f7adf5335253632a1a872985031f99` | 9f174de / ce6209f | dblp-2026-10-03-tcs-v1 |
| B-real Hadoop burst (attempt 1) | FAILED | `run:v1:6646ad4e33a38c4c87cd1689565aa64d981bf25d7ae6ceecad1f9a9e816d32bc` | 992a935 / 89e77b4 | dblp-2026-10-03-tcs-v1 |
| B-real Hadoop burst (attempt 2) | COMPLETED | `run:v1:ee3721ae3562e68fefdf79648a3cd7df3f86f686faab58f781ed5f41dfe1515e` | 9f174de / ce6209f | dblp-2026-10-03-tcs-v1 |
| F1 Spark invalid config (attempt 1) | FAILED (intended failure) | `run:v1:cac5ccfa357fc5dbd9d1117d213bf4518357195dc77624c749d11a5c76cb9f2c` | 0e9c79a / 793b7eb | sample-manifest-v1 |
| F1 Spark Part A invalid config (attempt 2) | FAILED (intended failure) | `run:v1:2eb326899a537d9dc3be7a469559ef1ec80de210a10e6af0c591b0ca375af250` | 1a37b69 / 89e77b4 | dblp-2026-10-03-tcs-v1 |
| Phase 16 Spark Part B rerun (real path pairs) | COMPLETED, 2026-11-29T00:25:01Z-00:37:27Z, cluster j-07272351KYZFZWZ4EDLT | `run:v1:bebf9533c02b1248244bf02cd336c06174b306e622abd0a87508e09e4f2be836` | dbaecd3 / dbaecd3 | dblp-2026-10-03-tcs-v1 |

Earlier sample-v1 runs (A-hadoop attempts 1-5, B-hadoop-burst attempt 1) are in the same directory; attempt 5 (`run:v1:88e830d7...5309`) and burst attempt 1 (`run:v1:a538d9cc...5987`) COMPLETED, attempts 1-4 FAILED-CLUSTER-UNVERIFIED.

Experiment runs (`experiments/results/**`, each sealed by its own SHA256SUMS; status from run.json):

| Run ID | Status |
|---|---|
| `p15-d-query-load-c1-20261127T070315Z-8ae0b7866258` | COMPLETED (2xx 240, 429 469, 5xx 0) |
| `p15-d-query-load-c3-20261128T031023Z-252ff067a1ce` | COMPLETED (2xx 240, 429 1308, 5xx 0) |
| `p15-d-query-load-c5-20261127T070744Z-8ae0b7866258` | COMPLETED (2xx 240, 429 2995, 5xx 0) |
| `p15-d-query-load-c10-20261127T071124Z-8ae0b7866258` | COMPLETED (2xx 241, 429 5540, 5xx 0) |
| `p15-f-idempotency-20261128T031713Z-135dafb11f34` | COMPLETED, verdict ALL_MATCH |
| `p15-f-recovery-task-stop-20261128T031801Z-058da0ecdd61` | COMPLETED |
| `p15-f-idempotency-after-restart-20261128T034326Z-1a37b69fd086` | FAILED (command_exit 2), kept as a negative result |
| `p15-f-idempotency-after-restart-20261128T034411Z-1a37b69fd086` | COMPLETED, verdict ALL_MATCH |
| `p16-g4-answer-capture-20261129T030752Z-3a0614bff2c8` | COMPLETED, verdict COMPLETE |

Also: `experiments/results/p15-d-ecs-taskcount-20261128T031018Z.txt`, `experiments/results/p15-f-recovery-human-capture.txt`.

## 6. Prompt and model versions

| Item | Value | Status |
|---|---|---|
| Runtime synthesis | Template synthesizer `template-synthesizer-v1`. Fixture mode: no live LLM call, no live embedding call, Neptune and S3 Vectors not exercised (aws mode not built) | VERIFIED (mode `fixture` in service.started; RagVersions.scala) |
| Rule and schema versions (`modules/rag/.../runtime/RagVersions.scala`, unchanged between 0c82710 and HEAD) | plannerRules `query-planner-rules-v1`; resolverRules `researcher-resolver-rules-v1`; queryPlanSchema `rag-query-plan-schema-v1`; evidenceBundle `rag-evidence-bundle-v3`; answerClaimSchema `rag-answer-claim-schema-v1`; verifierRules `claim-verifier-rules-v1`; answerAssembly `answer-assembly-rules-v1`; auditRecordSchema `rag-audit-record-schema-v1`; exportReader `graph-export-reader-v2`; componentGuards `pipeline-component-guards-v1` | VERIFIED (source) |
| Model prompt (unused at runtime) | `answer-synthesis-prompt-v1`: `prompts/answer-synthesis/v1/system.txt` sha256 `960b45692bc14993ebd6bc3a4a7bf504ce0ad4219167f2d66791620fd57c1730`; `answer-claims.schema.json` sha256 `ab019def0973f11bba28cb263834f28dd2d29248e727dea75b5543d01dd48a1c` | VERIFIED (hashes) |
| Model IDs | Config defaults `placeholder-embedding-model` and `placeholder-generation-model` (`core-reference.conf`). Production embedding model named in code, never called: `amazon.titan-embed-text-v2:0`. No generation model was used | VERIFIED (source); deployed task env values NOT_VERIFIED (not read, the guard blocks env queries) |
| Version map on live answers | The `/v1/explain/{queryId}` response carries `promptVersions`; not captured live in this manifest | NOT_VERIFIED (see the smoke record, optional block 2) |

## 7. Test counts

| Item | Value | Status |
|---|---|---|
| `sbt check` | 793 tests, 0 failed, 0 errors, 2 skipped, exit 0 (Phase 16 step 5, `docs/agent-runs/phase-16/step5-evaluation-doc-documentation-engineer.md` line 14; also step4b) | CITED, not rerun by this agent. No module, build, or test change since (section 1). Marker `.claude/.last-test-run`: "all tests passed at 2026-11-29T05:40:25Z" |
| `sbt clean check` from a fresh clone | Phase 17 final gate item owned by test-engineer | NOT_VERIFIED here (pending test-engineer) |

## 8. Artifact checksums

| Artifact | sha256 | Status |
|---|---|---|
| `scholarchain-hadoop-jobs-ce6209f229ef5e6c23bf19a579f85a26dcbb2f2a.jar` | `9ce2291ca2d1bdd0d7ad3cc9d98f4d27714eecbfc535d049fecde69d25373ff0` | VERIFIED (`sha256sum -c` OK) |
| `scholarchain-spark-jobs-ce6209f229ef5e6c23bf19a579f85a26dcbb2f2a.jar` | `a36e0787ac5f333188e8ea55c4fb655941a478cd2040ce872f04135df9f1ea8f` | VERIFIED |
| `scholarchain-services-ce6209f229ef5e6c23bf19a579f85a26dcbb2f2a.jar` | `7dcf9cace114433b66941e003d6ed7e6a5294964ad2a2390fbfe48d81af55758` | VERIFIED |
| package manifest `target/package/ce6209f229ef5e6c23bf19a579f85a26dcbb2f2a-20261128T074008Z/manifest.json` | `4f61a8a798fdb6ac5ddc758a2667ba155bc9f7f8adfe0e28761d4415000929ca` | VERIFIED |
| `scholarchain-hadoop-jobs-dbaecd300d6c10e85ad76a377d17edf02e0409b7.jar` | `9ce2291ca2d1bdd0d7ad3cc9d98f4d27714eecbfc535d049fecde69d25373ff0` (byte-identical to ce6209f) | VERIFIED |
| `scholarchain-spark-jobs-dbaecd300d6c10e85ad76a377d17edf02e0409b7.jar` | `562bb9bc911684944d8cb39e5adc97bb8219ec8f1945eb3463e1688be41ac1ea`, 10996663 bytes | VERIFIED; S3 copy at `artifacts/spark/dbaecd3.../` has the same size (10996663) but no stored SHA-256, so content equality is NOT_VERIFIED |
| `scholarchain-services-dbaecd300d6c10e85ad76a377d17edf02e0409b7.jar` | `7dcf9cace114433b66941e003d6ed7e6a5294964ad2a2390fbfe48d81af55758` | VERIFIED |
| package manifest `target/package/dbaecd300d6c10e85ad76a377d17edf02e0409b7-20261128T235411Z/manifest.json` | `72444f6d4bb9a51397348a8b4110e7d9c6518e074eb93fce14b3cee55fd9e4d0` | VERIFIED |
| S3 copies of the ce6209f jars | not checked | NOT_VERIFIED (time box) |
| Path pairs `modules/spark/conf/real-10k-path-pairs-v1.txt` (Phase 16 rerun input, uploaded under `spark-conf/c24afa66.../`) | `7c5e0daad55c671bebe97b4f1c58b7f64b9cf2eafbfe764fe3dab6c56b5a0724` | VERIFIED; matches `docs/agent-runs/phase-16/step1-path-pairs-spark-engineer.md` line 23. Uploaded S3 copy NOT_VERIFIED |
| Path pairs `modules/spark/conf/bounded-dev-path-pairs.txt` (Phase 15 Part B input) | `d7d80d5e262ad6d52c0ded9dfe1c8733ec9f1e8c5ea2bd96c13738ab4000820e` | VERIFIED (working tree at HEAD; the run used the copy uploaded from c646e9f) |
| Spark config `modules/spark/conf/bounded-dev.conf` | `d0d3ecacc9ba5865b37a586b9812cb350369fc449b449df9398d67dec6a57156` | VERIFIED (working tree at HEAD; the runs used the copy uploaded from c646e9f) |
| Spark distribution `spark-3.5.8-bin-hadoop3-scala2.13.tgz` | SHA-512 `a90077cb4403684b5231a05b269d4c1175ec0a349a686c29c47c94462b1510eda2a9e6617ef6f9bb80de15fda3a00bf7ff8c943e605de3503541f77ad79082e9` | CITED: bootstrap argument in `reports/deployments/phase-16/P16-spark-part-b-real-pairs-evidence/emr-describe-cluster-final.json` and the Phase 15 A-real Spark evidence (the bootstrap verifies it before extracting, review-13). Not compared with the Apache-published .sha512 by this agent |
| Security scan `docs/agent-runs/phase-17/checkov-phase17.txt` | `db27afbc82d2eb8cb8b815b7e3d7360df13916315ce1a02cc5acd63b4a3e4115` | VERIFIED |

## 9. Final smoke test

Not part of this file. The final `scripts/smoke-test.sh dev` result is recorded separately under
`reports/deployments/phase-17/` (its own SHA256SUMS). At writing, the run is pending: the
deploy-engineer session has no `SCHOLARCHAIN_SMOKE_API_KEY`, so the human runs it with
`reports/deployments/phase-17/human-commands-smoke.md` (expected SHA 0c827107..., question
"Who are the coauthors of Alice Adams?", REQUIRE_READY=1). Last observed smoke: Phase 14,
9 of 9 PASS (`reports/deployments/2026-11-24-dev-phase-14.md`).

## 10. Known limitations carried into the release

- Runtime ran in fixture mode only: Neptune, S3 Vectors, and LLM answers were not exercised live
  (aws mode not built; experiments C, live E, and F5 NOT RUN).
- Failed and negative runs are kept and listed above (A-real Part B attempt 1, B-real attempt 1,
  F1 intended failures, idempotency-after-restart 034326Z, A-hadoop attempts 1-4).
- Real cleanup has not run; it waits for grading and an approved archive location (human gate).
