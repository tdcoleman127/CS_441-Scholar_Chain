# ScholarChain

Evidence-backed collaboration analysis over DBLP and open scholarly datasets, built with Scala 3,
Hadoop MapReduce, Spark, AWS, and Graph-RAG, by a team of Claude Code subagents under human
ratification.

## Authors

| Name | University email |
|---|---|
| `<Trenton Coleman>` | `<tcole21@uic.edu>` |

## Submission links

Values in angle brackets are placeholders that the human fills in before submission.

| Item | Link |
|---|---|
| Repository URL | `<https://github.com/tdcoleman127/CS_441-Scholar_Chain>` |
| Final tag and commit SHA | `<Phase 17: closing - final review APPROVE, README placeholders, closing gate>` at `<68395fd992af9958cf7b6c2eb61c4244004af47a>`. The deployed runtime image is built from `0c827107c5a0d8271619b013f81e5e9fa47b896a` ([release manifest](reports/releases/phase-17-final/manifest.md), section 1) |
| Final report | [reports/final-report.md](reports/final-report.md) (Phase 17 documentation pass B) |
| Demonstration video | `<https://drive.google.com/file/d/1cK1PLZYFPH9dZjrBVonjT0kwqscaT27c/view?usp=sharing>`; script: [docs/demo-script.md](docs/demo-script.md) |
| Deployed application | dev ALB, fixture mode; removed in the cleanup of 2026-12-15 (no ALB remains: [after-cleanup inventory](docs/agent-runs/phase-17/inventory-after-cleanup-dev.txt), section 3). Last smoke test before cleanup: PASSED, 9 of 9 ([smoke record](reports/deployments/phase-17/smoke-record-dev.md)) |
| Release manifest | [reports/releases/phase-17-final/manifest.md](reports/releases/phase-17-final/manifest.md) and [addendum 01 (final smoke)](reports/releases/phase-17-final/manifest-addendum-01-smoke.md) |
| Archived experiment results | [experiments/results/](experiments/results/) (sealed runs, each with `SHA256SUMS`), [experiments/phase-15/results-summary.md](experiments/phase-15/results-summary.md), [experiments/phase-16/eval/](experiments/phase-16/eval/results.md), pipeline records in [reports/deployments/phase-15/](reports/deployments/phase-15/) and [phase-16/](reports/deployments/phase-16/) |
| Resource inventory and planned cleanup date | Inventory before cleanup: [docs/agent-runs/phase-17/inventory-before-cleanup-dev.txt](docs/agent-runs/phase-17/inventory-before-cleanup-dev.txt). Inventory after cleanup: [docs/agent-runs/phase-17/inventory-after-cleanup-dev.txt](docs/agent-runs/phase-17/inventory-after-cleanup-dev.txt). Cleanup date: 2026-12-15, after grading finished (the planned date recorded earlier was `<11/29/26>`; [Phase 17 human gate](docs/agent-runs/phase-17/human-gate.md)). No evidence archive was made before cleanup |

## Problem statement

Questions such as "who are this researcher's strongest collaborators in 2015-2020, and which bridge
researchers connect these two communities" need a graph built from many partly overlapping
bibliographic sources. The same person appears under different name spellings and identifiers, the
same paper appears in several datasets, and a language model asked directly will invent
collaborations. ScholarChain parses DBLP and enrichment datasets at scale with Hadoop MapReduce,
resolves researchers and works conservatively, builds a temporal weighted coauthorship graph and its
metrics with Spark, loads the results into AWS stores, and answers questions through a REST API whose
every claim cites evidence (graph facts or hashed text) and passes a deterministic verifier. A claim
that cannot be verified is labeled unsupported or the runtime abstains.

## Architecture summary

Full diagrams: [docs/architecture.md](docs/architecture.md). Data lineage:
[docs/data-lineage.md](docs/data-lineage.md).

- **Build time (batch):** bounded samples and snapshots under `datasets/` go to the S3 raw and samples
  buckets. A Step Functions state machine (`infra/terraform/modules/workflow`) starts a transient EMR
  cluster per stage. Hadoop jobs (`modules/hadoop`, Jobs 1-7) extract DBLP records, normalize
  OpenAlex, Crossref, arXiv, and OpenCitations records, extract exact identifiers, block candidates,
  expand publication teams into coauthor pairs, and prepare graph exports. Entity resolution
  (`modules/entity-resolution`) decides matches. Spark Part A and Part B (`modules/spark`) build
  canonical researchers and the coauthorship graph and compute metrics, communities, a bridge
  measure, k-core, and bounded evidence paths, then write a partitioned export with load manifests.
  The Spark stages run on EMR 7.14 through a bootstrap action that installs Spark 3.5.8 for
  Scala 2.13 (`infra/terraform/modules/workflow/files/bootstrap-spark-scala213.sh`), because the
  default EMR Spark runtime is Scala 2.12.
- **Stores:** S3 (curated exports), DynamoDB (`scholarchain-<env>-*` tables), S3 Vectors (vector
  bucket and 5 indexes), and Amazon Neptune (optional, `enable_neptune`, not created). Adapters and
  loaders are in `modules/storage`. Only S3 holds pipeline output: no loader entrypoint exists, so
  DynamoDB, S3 Vectors, and Neptune were never loaded (see [Known limitations](#known-limitations)).
- **Runtime:** one Scala 3 services image (`modules/services`, built by `sbt dockerLocal`) runs as two
  ECS Fargate services, `api` and `worker`, behind an Application Load Balancer
  (`infra/terraform/modules/runtime`). The API calls the Graph-RAG pipeline in `modules/rag`: plan,
  resolve researchers, retrieve graph facts, build a bounded evidence bundle, synthesize typed
  claims, verify every claim deterministically, and answer or abstain. The deployed runtime runs in
  `fixture` mode on a synthetic 7-researcher release with the template synthesizer.

## Agentic workflow summary

The repository was built by 18 Claude Code subagents (`.claude/agents/*.md`) coordinated by the main
session acting as orchestrator, under the constitution in [CLAUDE.md](CLAUDE.md) and
[docs/agents.md](docs/agents.md) (owned by factory-engineer and referenced here, not restated).

- Hub and spoke: subagents never call each other; the orchestrator routes work orders and reports.
- One owner per path, enforced for Write and Edit by `.claude/hooks/guard-ownership.sh` (docs/agents.md
  section 4).
- Dangerous Bash and AWS calls are filtered by `.claude/hooks/guard-dangerous.sh`; `terraform apply`
  and `destroy` are denied to every agent. The human applies plans.
- The Stop hook (`.claude/hooks/verify-tests-ran.sh`) requires a fresh `sbt check` marker before a
  session reports implementation work complete.
- Every phase leaves `prompt.md`, agent reports, review and repair records, `human-gate.md`, and
  `commit.txt` under [docs/agent-runs/](docs/agent-runs/) (human-owned evidence).

## Agent catalog

Transcribed from [docs/agents.md](docs/agents.md) (sections 2, 4, 5, 6, 7) and the frontmatter and
"Report" sections of each `.claude/agents/<name>.md`. Every agent returns the shared report contract
of docs/agents.md section 11 (`STATUS`, `OWNER`, `WORK ORDER`, `FILES CREATED`, `FILES MODIFIED`,
`COMMANDS RUN`, `TEST RESULTS`, `VALIDATION RESULTS`, `ASSUMPTIONS`, `RISKS`, `MANUAL ACTION
REQUIRED`, `BLOCKED-ON OWNER`, `BLOCKED-ON EVIDENCE`, `NEXT GATE`); "Extra report fields" lists what
the role file adds after them. "Prerequisites" is the first step of each role file's procedure plus
any precondition stated in docs/agents.md. Example instructions are illustrations of the form, not
transcripts of archived work orders.

"Verification" lists runnable commands first, then the gate from docs/agents.md section 2. All
commands run from the repository root. sbt project IDs are the `lazy val` names in
[build.sbt](build.sbt): `core`, `hadoop`, `entityResolution`, `sparkAnalytics` (directory
`modules/spark`), `storage`, `rag`, `services`, and `contractTests` (directory `tests/contracts`).
Commands marked "(AWS)" need the deployed dev stack, may be run only by the agents mapped in
docs/agents.md section 7, and were not replayed for this README; their archived evidence is cited in
the sections below. Replay outcomes of the local commands are in the [Replay record](#replay-record).

### factory-engineer
- Purpose: creates and maintains the agent system from a human-ratified authority matrix; never self-ratifies.
- Owns: `CLAUDE.md`, `docs/agents.md`, `.mcp.json`, `.claude/settings.json`, `.claude/agents/*`, `.claude/hooks/*`, `.claude/commands/*`.
- Tools: Read, Grep, Glob, Write, Edit, Bash.
- Prerequisites: a stated constitutional change; human ratification and a Claude Code restart before it takes effect (docs/agents.md section 12).
- Example: "Use factory-engineer to propose an amendment mapping a new operational script in docs/agents.md section 7 and the guard tables. Present the full diff and stop."
- Verification: `bash .claude/hooks/validate-agent-files.sh` (expect final line `RESULT: PASS`). Gate: human ratification and a Claude Code restart.
- Report: its own contract (`.claude/agents/factory-engineer.md`, "Report contract"): Summary, Files touched, Privilege delta, Floor invariants, Audit results, Check results, Full diff, Ratification request.

### build-engineer
- Purpose: the sbt multi-project build, formatting rules, packaging, Docker image, aliases `fmt`, `check`, `packageJobs`, `dockerLocal`.
- Owns: `build.sbt`, `project/**` (structure of `project/Versions.scala`), `.scalafmt.conf`, `.gitignore`, `.gitattributes`, compose files, `docker/**`, `.gitkeep` placeholders.
- Tools: Read, Grep, Glob, Write, Edit, Bash, aws-docs search/read.
- Prerequisites: read CLAUDE.md, docs/agents.md, and the current build files.
- Example: "Use build-engineer to add a test dependency to the rag module and pin it in project/Versions.scala."
- Verification: `sbt check` (format check, compile, every unit and contract test, the load-time ledger consistency check, marker). Gate: code-reviewer.
- Extra report fields: `VERSION LEDGER`, `MODULE GRAPH`, `ENVIRONMENT INPUTS`, `COMPATIBILITY RISKS`.

### domain-engineer
- Purpose: immutable domain records, stable IDs, pair canonicalization, serialization and schema versions, configuration loader.
- Owns: `modules/core/**`.
- Tools: Read, Grep, Glob, Write, Edit, Bash.
- Prerequisites: read CLAUDE.md, docs/agents.md, and `modules/core`; identify every consumer of the change.
- Example: "Use domain-engineer to add a schema-versioned field to EvidenceBundle with a contract test."
- Verification: `sbt "core/test"` (includes `WireContractSuite`, `StableIdsSuite`, `ConfigLoaderSuite`), then `sbt check`. Gate: contract tests and code-reviewer.
- Extra report fields: `SAMPLE SERIALIZED RECORDS`, `STABLE ID FORMULAS`, `PAIR CANONICALIZATION RULE`, `CONFIGURATION PRECEDENCE`, `SCHEMA VERSIONS`.

### dataset-engineer
- Purpose: dataset manifest, bounded download and sampling scripts, samples, schema notes, license records.
- Owns: `datasets/**`.
- Tools: Read, Grep, Glob, Write, Edit, Bash, WebFetch (asks every time).
- Prerequisites: read CLAUDE.md, docs/agents.md, and `datasets/`; confirm the selected datasets. Dataset scripts run from the repository root (docs/agents.md section 7b).
- Example: "Use dataset-engineer to add a bounded OpenAlex sample with license and checksum records."
- Verification: `bash datasets/scripts/validate-datasets.sh` (expect `RESULT PASS`) and `bash datasets/scripts/record-sample-checksums.sh --check` (expect `result=ok`). Gate: manifest review.
- Extra report fields: `DATASETS`, `UNRESOLVED DATASET QUESTIONS`.

### hadoop-engineer
- Purpose: MapReduce jobs for DBLP extraction, source normalization, exact identifiers, blocking, team and pair expansion, graph export preparation, counters, rejected records.
- Owns: `modules/hadoop/**`.
- Tools: Read, Grep, Glob, Write, Edit, Bash.
- Prerequisites: read CLAUDE.md, docs/agents.md, `modules/core` contracts, and `datasets/` samples.
- Example: "Use hadoop-engineer to add a counter for oversize teams in Job 6 with a test."
- Verification: `sbt "hadoop/test"`; the local sample run with a determinism rerun is `sbt "hadoop/testOnly *LocalPipelineSuite"`; cross-module Hadoop suites: `sbt "contractTests/testOnly *Hadoop*"`. EMR sample run (AWS, deploy-engineer): `bash scripts/run-bounded-pipeline.sh dev`. Gate: deterministic outputs, then test-engineer and code-reviewer.
- Extra report fields: `JOB GRAPH`, `KEY-VALUE CONTRACTS`, `PARTITION COUNTS`, `COUNTERS`, `REJECTED RECORDS`, `OUTPUT PATHS`, `MAX TEAM SIZE AND LARGEST PAIR EXPANSION`, `LARGEST BLOCK`.

### entity-resolution-engineer
- Purpose: identifier rules, normalization, blocking keys, match features, versioned thresholds, adjudication, gold-set evaluation.
- Owns: `modules/entity-resolution/**`.
- Tools: Read, Grep, Glob, Write, Edit, Bash.
- Prerequisites: read CLAUDE.md, docs/agents.md, the `modules/core` match contracts, and the current policy.
- Example: "Use entity-resolution-engineer to evaluate policy v1 against the gold set and report precision and recall by path."
- Verification: `sbt "entityResolution/test"`; evaluator unit tests `sbt "entityResolution/testOnly *EvaluatorSuite *GoldWorksheetSuite"`; gold-set evaluation (prints the confusion matrix by path; human-run only, because guard-dangerous.sh blocks `sbt runMain` for every agent) `sbt "entityResolution/runMain edu.uic.cs441.scholarchain.er.WorksheetEvalMain modules/entity-resolution/gold/v1/labeling-worksheet-v1.csv"`, whose archived output is [04-er-gold-eval-v5.txt](experiments/phase-16/offline/raw/04-er-gold-eval-v5.txt) (command as recorded in [the offline manifest](experiments/phase-16/offline/manifest.yaml), R04). Gate: match-policy review and code-reviewer.
- Extra report fields: `POLICY VERSION`, `FEATURES`, `THRESHOLDS`, `MODEL AND PROMPT VERSIONS`, `CONFUSION MATRIX`, `PRECISION/RECALL/F1 BY PATH`, `UNRESOLVED RATE`, `REPRESENTATIVE ERRORS`.

### spark-engineer
- Purpose: canonical researchers, temporal weighted coauthorship graph, metrics, components, paths, communities, bridges, k-core, evidence paths.
- Owns: `modules/spark/**`.
- Tools: Read, Grep, Glob, Write, Edit, Bash.
- Prerequisites: read CLAUDE.md, docs/agents.md, `modules/core`, and the Hadoop and entity-resolution output formats.
- Example: "Use spark-engineer to add a known-graph test for the bridge measure."
- Verification: `sbt "sparkAnalytics/test"` (includes `PartASuite`, `PartBSuite`, `ConstrainedClosureSuite`, `PathPairSelectionSuite`); cross-module graph suites `sbt "contractTests/testOnly *GraphAnalyticsSuite *IdentityVetoEndToEndSuite"`. EMR sample run (AWS, deploy-engineer): `bash scripts/run-bounded-pipeline.sh dev`. Gate: output invariants and code-reviewer.
- Extra report fields: `JOB DAG`, `METRIC DEFINITIONS AND PARAMETERS`, `OUTPUT INVARIANTS`, `STAGE METRICS (shuffle, skew)`, `OUTPUT PATHS`.

### storage-engineer
- Purpose: storage ports, adapters, and idempotent loaders for S3, Neptune, DynamoDB, S3 Vectors (OpenSearch optional, not implemented).
- Owns: `modules/storage/**`.
- Tools: Read, Grep, Glob, Write, Edit, Bash, aws-docs search/read.
- Prerequisites: read CLAUDE.md, docs/agents.md, `modules/core`, and the Spark output formats; check service API details with aws-docs.
- Example: "Use storage-engineer to add a conditional-write test for the DynamoDB run record."
- Verification: `sbt "storage/test"` (the 2 live tests in `AwsIntegrationSuite` are skipped unless live AWS settings are supplied; these are the 2 skipped tests of `sbt check`); cross-module fault suites `sbt "contractTests/testOnly *StorageFaultSuite *VectorIngestionSuite"`. No local command runs the bounded load test, and no loader entrypoint exists (see Known limitations). Gate: bounded load test and code-reviewer.
- Extra report fields: `STORE KEYS AND IDEMPOTENCY RULES`, `QUERY BOUNDS`, `RETRY AND TIMEOUT POLICY`, `LOAD TEST RESULTS`, `REQUIRED IAM ACTIONS (for infra-engineer)`.

### rag-engineer
- Purpose: query plans, researcher resolution, graph and semantic retrieval, fusion, embedding text, evidence bundles, prompts, synthesis, claim verification, injection defenses.
- Owns: `modules/rag/**`, `prompts/**`.
- Tools: Read, Grep, Glob, Write, Edit, Bash, aws-docs search/read.
- Prerequisites: read CLAUDE.md, docs/agents.md, `modules/core` evidence contracts, and storage ports.
- Example: "Use rag-engineer to add a verifier rule test for a claim citing an out-of-bundle evidence ID."
- Verification: `sbt "rag/test"`; offline retrieval and answer benchmarks `sbt "rag/testOnly *RetrievalBenchmarkSuite *GraphRagBenchmarkSuite"`; groundedness and injection suites `sbt "contractTests/testOnly *RagGroundingSuite *PromptInjectionSuite"`. Gate: retrieval and groundedness evaluation, then code-reviewer.
- Extra report fields: `QUERY OPERATIONS ALLOWLIST`, `PROMPT AND MODEL VERSIONS`, `RETRIEVAL METRICS`, `CLAIM SUPPORT RATE`, `INJECTION TEST RESULTS`.

### service-engineer
- Purpose: REST models and routes, error model, validation, authentication, tracing, health and readiness, runtime composition.
- Owns: `modules/services/**`.
- Tools: Read, Grep, Glob, Write, Edit, Bash.
- Prerequisites: read CLAUDE.md, docs/agents.md, the API contract, and the `rag` and `storage` ports.
- Example: "Use service-engineer to return 422 UNSUPPORTED_CONSTRAINT for a venue filter, with an API test."
- Verification: `sbt "services/test"`; API contract and adversarial suites `sbt "contractTests/testOnly *ApiContractSuite *ApiAdversarialSuite"`; then `sbt check`. Gate: code-reviewer.
- Extra report fields: `ROUTES CHANGED (method, path, status codes)`, `LIMITS AND TIMEOUTS`, `SAMPLE REQUEST AND RESPONSE`.

### test-engineer
- Purpose: adversarial and cross-module tests with exact pass and fail counts; never fixes production code.
- Owns: `tests/**`.
- Tools: Read, Grep, Glob, Write, Edit, Bash (Write and Edit limited to `tests/**`).
- Prerequisites: read CLAUDE.md, docs/agents.md, the contracts, and the modules under test.
- Example: "Use test-engineer to attack the Phase 10 API with malformed JSON, oversize bodies, and replayed idempotency keys."
- Verification: `sbt "contractTests/test"` (the whole `tests/**` tree; its `Passed: Total N, Failed F, Errors E` line gives the exact counts), then `sbt check` for every test tree. Gate: exact pass/fail report; failures go to the module owner.
- Extra report fields: `COUNTS (passed/failed/skipped, by suite)`, `FAILING TESTS`, `REQUIREMENT COVERAGE`, `RESIDUAL RISKS`.

### code-reviewer
- Purpose: adversarial read-only review; returns APPROVE or REQUEST_CHANGES.
- Owns: nothing (review reports are returned, not written).
- Tools: Read, Grep, Glob, Bash (fenced to evidence commands by guard-dangerous.sh `READ_ONLY_AGENTS`).
- Prerequisites: `git diff` and `git status` for the full change set; read every touched file.
- Example: "Use code-reviewer to review the uncommitted Phase 13 diff."
- Verification: the verdict is a judgement, so no command reproduces it. These commands check its scope and form: `git status --short` and `git diff --stat` (the review must cover every changed file listed), `git status --short` again after the review (a read-only reviewer leaves the tree unchanged), and `grep -rn "^VERDICT:" docs/agent-runs/phase-17` (each archived review has one `VERDICT: APPROVE` or `VERDICT: REQUEST_CHANGES` line). Gate: verified read-only verdict.
- Extra report fields: `VERDICT: APPROVE | REQUEST_CHANGES`, `FINDINGS` (severity, file:line, failure input, impact, owner).

### infra-engineer
- Purpose: Terraform for the whole AWS environment and every operational script.
- Owns: `infra/terraform/**`, `scripts/**`, `.github/workflows/**`.
- Tools: Read, Grep, Glob, Write, Edit, Bash, `mcp__aws-mcp__aws___call_aws`, Terraform registry (7 read tools), aws-docs search/read, GitHub Actions read (3 tools).
- Prerequisites: read CLAUDE.md, docs/agents.md (sections 7 and 8), and the current Terraform; inspect live state read-only.
- Example: "Use infra-engineer to run `bash scripts/plan.sh dev` and report the plan checksum, counts, IAM changes, and cost. Do not apply."
- Verification: `bash scripts/check.sh` (step 3 `bash -n` on every hook and script, step 5 `terraform fmt -check -recursive infra/terraform`, steps 6-7 `terraform validate` for `bootstrap` and `envs/dev`, plus `terraform test` where the root has tests); `bash scripts/check.sh --skip-sbt` runs the same gates without `sbt check`. Plan (AWS, infra-engineer or deploy-engineer): `bash scripts/plan.sh dev`. Gate: security scan, human plan sign-off, code-reviewer.
- Extra report fields: `STATEFUL REPLACEMENTS OR DESTROYS`, `PLAN SUMMARY`, `IAM CHANGES`, `ESTIMATED HIGH-COST RESOURCES`, `SCRIPT GATES ENCODED`, `REQUIRED ENVIRONMENT VARIABLES (names only)`.

### deploy-engineer
- Purpose: executes approved operations only through approved scripts; writes deployment and release records.
- Owns: `reports/deployments/**`, `reports/releases/**`.
- Tools: Read, Grep, Glob, Bash, Write, `mcp__aws-mcp__aws___call_aws` (no Edit).
- Prerequisites: approved plan checksum in a committed human gate, clean tree, HEAD is the approved commit, `sbt check` passed, code-reviewer APPROVE.
- Example: "Use deploy-engineer to run /deploy for dev at the approved plan checksum and write the deployment report."
- Verification: smoke test (AWS, deploy-engineer): `bash scripts/smoke-test.sh dev`. Locally: `bash -n scripts/smoke-test.sh` and `bash -n scripts/rollback.sh`, and, in `reports/deployments/phase-17/`, `sha256sum -c SHA256SUMS` (the archived deployment records are unchanged). Gate: approved plan, clean tree, smoke tests, rollback gate.
- Extra report fields: `COMMIT SHA`, `PLAN CHECKSUM`, `ACCOUNT / REGION / ENVIRONMENT`, `IMAGE DIGESTS AND TASK REVISIONS`, `HEALTH AND SMOKE RESULTS`, `ALARMS`, `ROLLBACK ACTIONS`, and for pipeline runs `RUN IDS, COUNTERS, OUTPUT PREFIXES, COST ESTIMATE`.

### experiment-engineer
- Purpose: experiment manifests, load generators, raw result collectors, derived tables and plots; runs approved experiments.
- Owns: `experiments/**`, `load-tests/**`.
- Tools: Read, Grep, Glob, Write, Edit, Bash, `mcp__aws-mcp__aws___call_aws`.
- Prerequisites: read CLAUDE.md, docs/agents.md (sections 7 and 8), and the manifest; human approval of the cost bound recorded.
- Example: "Use experiment-engineer to run /experiment with experiments/<manifest>.json."
- Verification: derived results reproduce from the sealed raw files: `bash experiments/phase-15/tools/make-plots.sh --check` (expect `RESULT status=REPRODUCED`) and `python -I -B experiments/phase-16/eval/tools/derive.py --check` (expect `RESULT status=REPRODUCED files=21`). Experiment run (AWS, experiment-engineer): `bash scripts/run-experiment.sh experiments/<manifest>.json`. Gate: reproducible run, immutable raw results.
- Extra report fields: `MANIFEST`, `RUN IDS AND START/END TIMES`, `SCALING EVENTS`, `KEY METRICS`, `ESTIMATED COST`, `FAILED RUNS`, `RAW DATA LOCATIONS`, `LIMITATIONS`.

### documentation-engineer
- Purpose: README, docs (except docs/agents.md, docs/agent-runs/**, docs/incidents/**), final report, diagrams, demo script.
- Owns: `README.md`, `docs/**` (with those exclusions), `reports/final-report.md`.
- Tools: Read, Grep, Glob, Write, Edit, Bash.
- Prerequisites: read CLAUDE.md, docs/agents.md, archived phase evidence, and experiment outputs.
- Example: "Use documentation-engineer to update the runbook from the Phase 14 deployment report."
- Verification: replay every command in the [Replay record](#replay-record), for example `bash .claude/hooks/validate-agent-files.sh`, `sbt check`, and `bash scripts/check.sh --skip-sbt`, and compare with the recorded outcome. No link-check script is committed; links are checked by resolving each relative link against the tree. Gate: link check, command replay, evidence review.
- Extra report fields: `COMMANDS REPLAYED (with outcome)`, `CLAIMS WITHOUT EVIDENCE`, `BROKEN LINKS`.

### incident-responder
- Purpose: evidence-first diagnosis; bounded rollback and recovery actions.
- Owns: `docs/incidents/**`.
- Tools: Read, Grep, Glob, Bash, Write, Edit, `mcp__aws-mcp__aws___call_aws`, aws-docs search/read.
- Prerequisites: diagnose read-only first (service state, stopped-task reasons); may run only rollback and smoke-test scripts.
- Example: "Use incident-responder to run /incident for failing /readyz on dev."
- Verification: after a bounded action, the smoke test (AWS): `bash scripts/smoke-test.sh dev`; rollback (AWS, asks the human): `bash scripts/rollback.sh dev <git-sha|api-task-definition-revision>`. Locally: `bash -n scripts/rollback.sh` and `bash -n scripts/smoke-test.sh`. `docs/incidents/` is empty: no incident was recorded. Gate: human escalation for data, security, or destructive actions.
- Extra report fields: `INCIDENT ID`, `HYPOTHESIS AND EVIDENCE`, `ACTIONS TAKEN`, `DATA-INTEGRITY ASSESSMENT`, `FOLLOW-UPS (owner, item)`.

### dependency-updater
- Purpose: patch and minor version bumps in the dependency ledger, with release-note and vulnerability analysis.
- Owns: version values (string literals only) in `project/Versions.scala`.
- Tools: Read, Grep, Glob, Edit, Bash, WebSearch, WebFetch, GitHub releases read (2 tools); no Write.
- Prerequisites: list current versions from `project/Versions.scala`.
- Example: "Use dependency-updater to check for patch releases of the AWS SDK and update the ledger."
- Verification: `sbt check` (its load-time ledger consistency check fails if `project/build.properties`, `.scalafmt.conf`, or `docker/services/Dockerfile` disagrees with the ledger). Gate: vulnerability review, code-reviewer, human merge.
- Extra report fields: `CHANGES (library, old version -> new version, reason, risk)`, `VULNERABILITIES ADDRESSED`, `DEFERRED MAJOR UPGRADES`.

## Required local software

Versions are pinned in `project/Versions.scala`, `project/build.properties`, and the Terraform lock
files; this list names the tools only.

- JDK and sbt (sbt version from `project/build.properties`).
- Git and Git Bash (the hooks and scripts are bash; the reference machine is Windows with Git for
  Windows, see docs/agents.md section 5 for the bash dependency).
- Terraform (for `scripts/check.sh` steps 5-7 and `scripts/plan.sh`).
- Docker engine (for `sbt dockerLocal`, `scripts/package.sh` without `--skip-image`, and
  `scripts/deploy.sh`).
- Python 3.8+ (used by `datasets/scripts/validate_datasets.py` and `scripts/package.sh`).
- AWS CLI v2 (cloud steps only).
- Claude Code; `uv` (for `uvx`) and Docker for the MCP servers in `.mcp.json` (docs/agents.md section 9).

## AWS prerequisites

- An AWS account and Region approved by the human (the archived plans target `us-east-1`).
- IAM Identity Center profiles. Agents use only the read-only profile `scholarchain-readonly`
  (permission set ScholarChainReadOnly, docs/agents.md section 9). The human uses separate profiles
  for apply, image push, deployment, and pipeline runs; the scripts refuse admin-named push profiles
  (`docs/agent-runs/phase-14/human-gate.md`).
- `aws sso login --sso-session scholarchain` before starting Claude Code (docs/agents.md section 9).
- Terraform backend: `infra/terraform/envs/dev/backend.hcl` created by the human from
  `backend.hcl.example`, or the local-backend fallback `local_backend_override.tf` (see
  `scripts/plan.sh` header).
- `infra/terraform/envs/dev/dev.tfvars` created by the human from `dev.tfvars.example` (uncommitted).

## Environment variable names (no values)

Names only; values are never committed. Secrets are referenced by ARN from AWS Secrets Manager.

| Used by | Variables |
|---|---|
| MCP servers (`.mcp.json`) | `SCHOLARCHAIN_GITHUB_READONLY_PAT` (secret, shell only), `SCHOLARCHAIN_AWS_READONLY_PROFILE`, `AWS_REGION` |
| Services process (`modules/services`) | `SCHOLARCHAIN_RUNTIME_MODE` (`fixture` or `aws`, required), `SCHOLARCHAIN_API_KEYS` (JSON array of key digests, injected from Secrets Manager), `SCHOLARCHAIN_RELEASE_RUN_ID` (aws mode), `SCHOLARCHAIN_SVC_*` limits (for example `SCHOLARCHAIN_SVC_PORT`, `SCHOLARCHAIN_SVC_MAX_BODY_BYTES`, `SCHOLARCHAIN_SVC_RATE_LIMIT_PER_S`, `SCHOLARCHAIN_SVC_SYNC_DEADLINE_MS`), plus the core configuration variables (`SCHOLARCHAIN_AWS_REGION`, `SCHOLARCHAIN_CURATED_BUCKET`, `SCHOLARCHAIN_DYNAMODB_TABLE_PREFIX`, `SCHOLARCHAIN_GRAPH_*`, `SCHOLARCHAIN_ER_*`, `SCHOLARCHAIN_BRIDGE_*`) |
| `scripts/check.sh` | optional `SCHOLARCHAIN_CHECK_SBT_TIMEOUT_SECONDS`, `SCHOLARCHAIN_CHECK_TF_TIMEOUT_SECONDS` |
| `scripts/plan.sh` | optional `SCHOLARCHAIN_PLAN_TIMEOUT_SECONDS`, `SCHOLARCHAIN_PLAN_RECORD_FILE` |
| `scripts/package.sh --push` | `SCHOLARCHAIN_PUSH_PROFILE`, `SCHOLARCHAIN_AWS_REGION`, `SCHOLARCHAIN_ECR_REPOSITORY_NAME` |
| `scripts/deploy.sh` | `SCHOLARCHAIN_APPROVED_PLAN_SHA256`, `SCHOLARCHAIN_AWS_REGION`, `SCHOLARCHAIN_ECR_REPOSITORY_URL`, `SCHOLARCHAIN_API_TASK_DEFINITION_ARN`, `SCHOLARCHAIN_WORKER_TASK_DEFINITION_ARN`; optional `SCHOLARCHAIN_DEPLOY_RECORD_FILE`, `SCHOLARCHAIN_DEPLOY_STABLE_TIMEOUT_SECONDS`, `AWS_PROFILE` |
| `scripts/smoke-test.sh` | `SCHOLARCHAIN_AWS_REGION`, `SCHOLARCHAIN_SMOKE_BASE_URL`, `SCHOLARCHAIN_SMOKE_API_KEY`; optional `SCHOLARCHAIN_SMOKE_EXPECTED_SHA`, `SCHOLARCHAIN_SMOKE_REQUIRE_READY`, `SCHOLARCHAIN_SMOKE_QUESTION` |
| `scripts/rollback.sh` | `SCHOLARCHAIN_AWS_REGION`; optional `SCHOLARCHAIN_ROLLBACK_RECORD_FILE`, `SCHOLARCHAIN_DEPLOY_STABLE_TIMEOUT_SECONDS` |
| `scripts/run-bounded-pipeline.sh` | `SCHOLARCHAIN_PIPELINE_STAGE` and the stage inputs named in its header (for example `SCHOLARCHAIN_PIPELINE_STATE_MACHINE_ARN`, `SCHOLARCHAIN_HADOOP_JAR_URI`, `SCHOLARCHAIN_SPARK_JAR_URI`, `SCHOLARCHAIN_HADOOP_RUN_OUTPUT`, `SCHOLARCHAIN_ER_DECISIONS_URI`, `SCHOLARCHAIN_SPARK_PART_A_RUN_DIR`, `SCHOLARCHAIN_SPARK_PATH_PAIRS_URI`), `AWS_PROFILE` (pipeline-runner role) |
| `scripts/run-experiment.sh` | manifest-driven; `SCHOLARCHAIN_EXPERIMENT_*` names are set by the script for the experiment (see its header) |
| `datasets/scripts/*` | `SCHOLARCHAIN_DATA_DIR`, `SCHOLARCHAIN_CROSSREF_MAILTO` (see `datasets/dataset-manifest.yaml`) |

## Build, format, test, and package (local, no AWS)

All commands run from the repository root. "Replayed" means documentation-engineer ran the command on
2026-11-29 in the working tree, not in a clean clone, and saw the stated output. The tree's content
equals `135c703`: the Phase 17 step 3 files were committed during this pass and contain no source.

| Purpose | Command | Replay status |
|---|---|---|
| Format all Scala sources | `sbt fmt` | not replayed (it rewrites files); the format check runs inside `sbt check` |
| Definition of done: format check, compile, Test/compile, every unit and contract test, marker | `sbt check` | replayed: exit 0; 8 test summaries, 160 + 73 + 70 + 93 + 63 + 191 + 83 + 60 = 793 tests, 0 failed, 0 errors, 2 skipped (in the 73-test summary); `[success] Total time: 370 s`; marker `sbt check: all tests passed at 2026-11-29T09:17:33.614006700Z`. Same count as the Phase 16 replay ([evaluation.md section 8](docs/evaluation.md#8-reproduction)) |
| Clean build from a fresh clone | `sbt clean check` | Phase 17 final gate. Run by the human in a clean clone at `ca15304` (`sbt -batch clean check`): `[success] Total time: 492 s`, 793 tests, 791 passed, 2 skipped, 0 failed, 0 errors, 0 `[error]` lines ([clean-checkout-check.md](docs/agent-runs/phase-17/clean-checkout-check.md)). Not replayed by documentation-engineer; test-engineer's official report follows separately |
| Validate agents, hooks, settings, MCP, commands | `bash .claude/hooks/validate-agent-files.sh` | replayed: exit 0, 103 `PASS` lines, 0 `FAIL`, final line `RESULT: PASS` |
| Non-cloud repository gate (validator, JSON, `bash -n`, datasets, Terraform fmt/validate/test, `sbt check`, tree unchanged) | `bash scripts/check.sh` | replayed as `bash scripts/check.sh --skip-sbt` (sbt check replayed separately above): steps 1-7 and 9 OK (validator, JSON, `bash -n`, datasets, `terraform fmt -check`, `terraform validate` for bootstrap and envs/dev, tree unchanged), step 8 SKIPPED; final line `RESULT status=INCOMPLETE git_sha=135c703... failed=none`, exit 3 (INCOMPLETE is the expected status when a step is skipped). The full run without flags was not replayed |
| Dataset manifest, schemas, sample checksums | `bash datasets/scripts/validate-datasets.sh` | replayed: `RESULT PASS passed=382 failed=0 warnings=7` |
| Verify sample checksums | `bash datasets/scripts/record-sample-checksums.sh --check` | replayed: `STEP sample-checksums action=check result=ok files=7` |
| One test suite (claim verification) | `sbt "contractTests/testOnly *RagGroundingSuite"` | replayed (with `-batch`): `Passed: Total 16, Failed 0, Errors 0`, exit 0 |
| EMR job jars | `sbt packageJobs` | not replayed. Jar checksums at `ce6209f` and `dbaecd3` are in the [release manifest](reports/releases/phase-17-final/manifest.md), section 8 |
| Local services image (Docker) | `sbt dockerLocal` | not replayed. The deployed image digest is `sha256:12049aab...94a2` (release manifest, section 2) |
| Jars, assembly, image, and manifest at the current commit | `bash scripts/package.sh` (asks the human; `--skip-image` for jars only) | not replayed; package manifests listed in the release manifest, section 8 |

## Bounded sample run

- **Local, no AWS.** No source-controlled script runs the whole pipeline locally. `sbt check` runs the
  jobs and analytics on small inputs, including suites that read `datasets/samples/` (for example
  `modules/hadoop/src/test/.../DblpParserSuite.scala` and
  `tests/contracts/.../hadoop/HadoopCo4SamplesSuite.scala`). Replayed as part of `sbt check` above.
  Local Spark Part A and Part B runs by the human (local mode, no manifest) are in
  [docs/agent-runs/phase-15/local-spark-results.md](docs/agent-runs/phase-15/local-spark-results.md).
- **Cloud, bounded EMR run.** Runner: deploy-engineer through `/run-pipeline` (ask prompt), under the
  pipeline-runner role. The read-only profile cannot start it.

  ```bash
  export AWS_PROFILE=<profile that assumes scholarchain-dev-pipeline-runner>
  export SCHOLARCHAIN_PIPELINE_STAGE=hadoop        # then spark-part-a, then spark-part-b
  bash scripts/run-bounded-pipeline.sh dev         # stage inputs: see the script header
  ```

  Not replayed by documentation-engineer (cloud; no new EMR run in Phase 17 by human decision).
  Replayed in Phase 15 and 16 evidence, on the real DBLP extract `dblp-real-10k` (9520 records,
  snapshot `dblp-2026-10-03-tcs-v1`):

  | Stage | Status | Record |
  |---|---|---|
  | Hadoop (Jobs 1-7) | COMPLETED; 9520 in, 9520 accepted; 37436 pairs; 215511 candidates | [A-real-hadoop-attempt1.record](reports/deployments/phase-15/A-real-hadoop-attempt1.record) |
  | Entity resolution (off-cluster, human) | accepted 30500, conflict 1603, rejected 25881, unresolved 157527 | [run-A-real-hadoop-deploy-engineer.md](docs/agent-runs/phase-15/run-A-real-hadoop-deploy-engineer.md) |
  | Spark Part A (Scala 2.13 bootstrap) | COMPLETED; 23150 researchers, 36594 edges, 24 invariants pass | [A-real-spark-part-a-attempt1.record](reports/deployments/phase-15/A-real-spark-part-a-attempt1.record) |
  | Spark Part B attempt 1 | FAILED (k-core cap 20), kept | [A-real-spark-part-b-attempt1.record](reports/deployments/phase-15/A-real-spark-part-b-attempt1.record) |
  | Spark Part B attempt 2 (cap 200, repair 6) | COMPLETED; 44 k-core rounds; 15 invariants pass | [A-real-spark-part-b-attempt2.record](reports/deployments/phase-15/A-real-spark-part-b-attempt2.record) |
  | Spark Part B rerun with real path pairs (Phase 16) | COMPLETED 2026-11-29T00:25:01Z-00:37:27Z; paths found 4, beyond depth 1, disconnected 2, endpoint missing 1 | [P16-spark-part-b-real-pairs.record](reports/deployments/phase-16/P16-spark-part-b-real-pairs.record) |

  Counts are from [experiments/phase-15/results-summary.md](experiments/phase-15/results-summary.md#a-real-end-to-end-on-emr-on-real-dblp-data-dblp-real-10k)
  and [docs/evaluation.md section 2](docs/evaluation.md#2-graph-correctness). The Phase 16 rerun is the
  bounded-pipeline rerun evidence cited for the Phase 17 gate ([Phase 17 prompt](docs/agent-runs/phase-17/prompt.md), "Phase 17 additions").

## Terraform format, validate, and plan

| Purpose | Command | Replay status |
|---|---|---|
| Format check | `terraform fmt -check -recursive infra/terraform` (also step 5 of `scripts/check.sh`) | see the `scripts/check.sh` row above |
| Validate (no backend, no credentials) | run by `scripts/check.sh` steps 6-7 (`init -backend=false` into a temporary `TF_DATA_DIR`, then `terraform validate` and `terraform test`) | see the `scripts/check.sh` row above |
| Plan (read-only profile, saved plan, summary with SHA-256) | `bash scripts/plan.sh dev` | replayed in Phase 17 evidence: fmt OK, "Success! The configuration is valid.", "No changes", plan sha256 `abca61af00f11ce6bbf5227bb7692eae33a8196f47c30c4217d38dbadd3cee86`, 0 add / 0 change / 0 destroy ([step 2 report](docs/agent-runs/phase-17/step2-final-infra-infra-engineer.md); accepted in the [Phase 17 human gate](docs/agent-runs/phase-17/human-gate.md)) |
| Security scan | `uvx --python 3.12 --from checkov python -m checkov.main -d infra/terraform --framework terraform --compact` | replayed in Phase 17 evidence: checkov 3.4.11, 594 passed, 0 failed, 48 skipped ([checkov-phase17.txt](docs/agent-runs/phase-17/checkov-phase17.txt)) |
| Apply | the human runs `terraform apply <plan file>` in `infra/terraform/envs/dev` outside Claude Code | never run by an agent |

Earlier approved plans: [docs/agent-runs/phase-14/human-gate.md](docs/agent-runs/phase-14/human-gate.md)
(deploy plan `8ce269bf...3668`) and the Phase 16 NAT-off plan (`fea2afef...385ca`, NAT deleted
2026-11-29T01:13:34Z, [Phase 16 human gate](docs/agent-runs/phase-16/human-gate.md)). Verified limits
and Region availability: [docs/service-limits.md](docs/service-limits.md).

## Deployment and smoke test

Procedure details and failure handling: [docs/runbook.md](docs/runbook.md).

```bash
bash scripts/plan.sh dev                 # infra-engineer or deploy-engineer; record the plan SHA-256
# human: review, approve in docs/agent-runs/phase-NN/human-gate.md, terraform apply <plan file>
bash scripts/deploy.sh dev               # deploy-engineer (ask prompt); needs SCHOLARCHAIN_APPROVED_PLAN_SHA256
bash scripts/smoke-test.sh dev           # deploy-engineer, incident-responder, experiment-engineer
bash scripts/rollback.sh dev <git-sha>   # deploy-engineer, incident-responder (ask prompt)
```

None was replayed by documentation-engineer (cloud). Recorded results:

- **Deploy** (Phase 14, run by the human, verified read-only by deploy-engineer): commit `0c82710`,
  `RESULT status=DEPLOYED`, image digest `sha256:12049aababb263f53bffaae3eaa7d271cae18a15ce3c85fe7a94d2bfd8db94a2`,
  task definitions `scholarchain-dev-api:2` and `scholarchain-dev-worker:2`
  ([reports/deployments/2026-11-24-dev-phase-14.md](reports/deployments/2026-11-24-dev-phase-14.md)).
  The same digest and revisions were still running on 2026-11-29 ([release manifest](reports/releases/phase-17-final/manifest.md), section 2).
- **Final smoke test** (Phase 17, run by the human with
  [human-commands-smoke.md](reports/deployments/phase-17/human-commands-smoke.md)):
  `RESULT status=PASSED expected_sha=0c827107c5a0d8271619b013f81e5e9fa47b896a ready=1`, exit 0, 9 of 9
  checks PASS, including the blocked and rejected cases 401, 409, and 400
  ([smoke record](reports/deployments/phase-17/smoke-record-dev.md),
  [raw copy](reports/deployments/phase-17/smoke-dev-redacted.txt)).
- **Rollback:** `scripts/rollback.sh` has not been run against dev. No gate failed, so no rollback
  was needed (smoke record, "Gate summary").

## API query examples

Route reference: [docs/api-reference.md](docs/api-reference.md). Replace `$BASE` with the ALB base URL
and keep the key in a file (`$KEYFILE`) so it never appears on screen or in shell history. Not replayed
by documentation-engineer (it holds no API key).

```bash
curl -s "$BASE/healthz"
curl -s "$BASE/readyz"
curl -s -X POST "$BASE/v1/query" \
  -H "Authorization: Bearer $(cat "$KEYFILE")" -H "Content-Type: application/json" \
  -H "Idempotency-Key: demo-0001" \
  --data '{"question": "Who are the coauthors of Alice Adams?", "mode": "synchronous",
           "retrieval": {"graphLimit": 5, "maxPathDepth": 2, "vectorLimit": 5}}'
curl -s -H "Authorization: Bearer $(cat "$KEYFILE")" "$BASE/v1/evidence/<evidenceId>"
curl -s -H "Authorization: Bearer $(cat "$KEYFILE")" "$BASE/v1/queries/<queryId>/evidence"
curl -s -H "Authorization: Bearer $(cat "$KEYFILE")" "$BASE/v1/explain/<queryId>"
```

Observed in Phase 17 (the human's run, [smoke record](reports/deployments/phase-17/smoke-record-dev.md)):

| Request | Result |
|---|---|
| `POST /v1/query` | 200 ANSWERED, `qry-f4dd26baf3aa83313e19ac9a27b95adc`: Alice Adams coauthored with Bob Brown |
| `GET /v1/evidence/evidence:v1:6bf64b1d...116c` | 200 |
| `GET /v1/queries/qry-f4dd.../evidence` | 200, 3 graph items, each with a `sha256:` content hash ([copy](reports/deployments/phase-17/query-evidence-redacted.json)) |
| `GET /v1/explain/qry-f4dd...` | **403 FORBIDDEN** by design: the route needs scope `query:read` and the smoke key holds only `query:write` and `evidence:read` ([copy](reports/deployments/phase-17/explain-redacted.json)). The explain content and its `promptVersions` were not observed live |

"Alice Adams" is a researcher in the synthetic fixture (`modules/services/.../services/LocalFixture.scala`,
7 researchers), served because the deployment runs with `SCHOLARCHAIN_RUNTIME_MODE=fixture`. These
answers come from fixture data through the template synthesizer, not from the real graph or an LLM.
Ten more captured answers (6 answered, 4 abstained, 0 errors) are in the sealed G4 run
[experiments/results/p16-g4-answer-capture/](experiments/results/p16-g4-answer-capture/p16-g4-answer-capture-20261129T030752Z-3a0614bff2c8/summary.txt).

## Experiment reproduction

```bash
bash scripts/run-experiment.sh experiments/<manifest>.json        # experiment-engineer, ask prompt
bash scripts/archive-evidence.sh --out <new dir> --experiment-dir <run dir>   # ask prompt
```

Offline regeneration and checks (no AWS):

| Command | Checks | Replay status |
|---|---|---|
| `bash experiments/phase-15/tools/make-plots.sh --check` | Phase 15 plots and tables regenerate byte for byte | replayed: `[make-plots] RESULT status=REPRODUCED` |
| `python -I -B experiments/phase-16/eval/tools/derive.py --check` | the 21 derived evaluation tables | replayed: `[derive] RESULT status=REPRODUCED files=21` |
| `cd experiments/phase-16/eval/raw && sha256sum -c SHA256SUMS` | the 8 frozen raw evaluation files | replayed: 8 of 8 `OK` |
| `cd experiments/phase-16/eval && sha256sum -c human-inputs.SHA256SUMS` | the human rating file | replayed: `g4-human-ratings-v1-filled.csv: OK` |

Results and where they live:

- Phase 15 pipeline, elasticity, query-load, and failure experiments: status table, figures, and 23
  limitations in [experiments/phase-15/results-summary.md](experiments/phase-15/results-summary.md);
  manifests under [experiments/phase-15/](experiments/phase-15/plan.yaml); sealed runs under
  [experiments/results/](experiments/results/); load generators in [load-tests/](load-tests/).
- Phase 16 evaluation (entity resolution, graph, retrieval, answers, performance, factory,
  reproducibility): [docs/evaluation.md](docs/evaluation.md); raw and derived files in
  [experiments/phase-16/eval/](experiments/phase-16/eval/results.md); the agentic factory write-up for
  phases 00-14 in [docs/evaluation/factory.md](docs/evaluation/factory.md).
- NOT RUN, with their reasons: C ([C-not-run.yaml](experiments/phase-15/C-not-run.yaml)), live E
  ([E-not-run.yaml](experiments/phase-15/E-not-run.yaml)), F5, B0, F0, F2 (results-summary, status
  table).

## Cleanup

`scripts/cleanup.sh` is human-only and denied to every agent (docs/agents.md section 7).

```bash
bash scripts/cleanup.sh dev              # list affected resources (read-only, default)
bash scripts/cleanup.sh dev --execute    # typed confirmation, deletes resources Terraform does not track
# human: archive evidence first, apply once with data_cleanup_mode = true, then terraform destroy in infra/terraform/envs/dev
```

- Inventory before cleanup (infra-engineer, read-only):
  [docs/agent-runs/phase-17/inventory-before-cleanup-dev.txt](docs/agent-runs/phase-17/inventory-before-cleanup-dev.txt)
  (sha256 `5dc18353...e8beee`).
- Cleanup rehearsal: the human ran `cleanup.sh dev` in list mode only. Last line
  `[cleanup] RESULT mode=list nothing deleted` ([cleanup-dryrun-dev.log](docs/agent-runs/phase-17/cleanup-dryrun-dev.log)).
  Accepted in the [Phase 17 human gate](docs/agent-runs/phase-17/human-gate.md).
- Real cleanup: done on 2026-12-15 by the human, outside Claude Code, after grading finished:
  `terraform apply` with `data_cleanup_mode = true`, `bash scripts/cleanup.sh dev --execute`,
  `terraform destroy` in `infra/terraform/envs/dev`, then the human emptied the Terraform state bucket,
  removed its bucket policy, and deleted it. No evidence archive was made before cleanup.
- Inventory after cleanup (infra-engineer, read-only, 2026-12-15, HEAD `0bfd7de`):
  [docs/agent-runs/phase-17/inventory-after-cleanup-dev.txt](docs/agent-runs/phase-17/inventory-after-cleanup-dev.txt).
  No project resource is still running or billed in any service queried directly or in any of the 17
  enabled regions. The account has 0 S3 buckets (section 9), so the curated bucket's `bounded-smoke/`
  prefix, the artifacts and logs buckets, and the partial outputs of failed attempts are gone.
- Remaining: the KMS key in PendingDeletion until 2026-12-22, the secret in scheduled deletion
  (expected on or after 2026-12-22), an empty Container Insights log group (not Terraform-managed), and
  non-billed history records. Outside project Terraform: the `scholarchain-project` budget, the IAM
  Identity Center permission-set roles, and the Identity Center customer-managed KMS key.
- Procedure, the full list of what remains, and the correction about the state bucket (deleted, not
  retained): [docs/runbook.md section 6](docs/runbook.md#6-cleanup).

## Reproducing the agentic workflow

This section lets a grader re-run the factory, not just the product.

### Tool versions and availability checks

Run each check command before step 1; a missing tool shows up as "command not found". "Pinned" values
come from a committed file. "Observed" values are what documentation-engineer saw when it ran the
check command on the reference machine (Windows 11, Git for Windows) on 2026-11-30. The tools used in
earlier phases were not recorded per phase, so an observed value shows the current machine state, not
a historical record. Where neither source exists, the cell says "not recorded".

| Tool | Version used | Source | Check command |
|---|---|---|---|
| Claude Code | 2.1.332 | observed (`2.1.332 (Claude Code)`); per-phase versions not recorded | `claude --version` |
| Model for the agents | No agent file sets a model (no `model:` key in any `.claude/agents/*.md`), so every subagent inherits the session model. This pass ran as `claude-opus-5-5` (Claude Opus 5.5). Commits `24a5f20`, `68d287f`, `49275eb`, and `67c13e0` carry `Co-Authored-By: Claude Opus 5.5`; the model of every other phase is not recorded | agent frontmatter; session; `git log` | `grep -n "^model:" .claude/agents/*.md` (no output means inherit); `/model` inside Claude Code |
| JDK | Amazon Corretto 17.0.20.1 (bytecode target 17) | observed; `javaRelease = "17"` in [project/Versions.scala](project/Versions.scala) | `java -version` |
| sbt | 1.12.15 (launcher script 2.0.9) | pinned in [project/build.properties](project/build.properties) and `Versions.sbt`; script version observed | `sbt --version` |
| Scala | 3.3.8 | pinned, `Versions.scala3` | `grep -n "scala3" project/Versions.scala` |
| scalafmt | 3.11.5 | pinned in [.scalafmt.conf](.scalafmt.conf) and `Versions.scalafmt` | `grep -n "^version" .scalafmt.conf` |
| Python | 3.14.0 (3.8 or later required) | observed | `python --version` |
| Terraform | 1.16.4 (constraint `>= 1.10.0, < 2.0.0`) | observed; constraint in `infra/terraform/envs/dev/versions.tf` and `infra/terraform/bootstrap/versions.tf` | `terraform version` |
| AWS CLI | 2.37.9 | observed (`aws-cli/2.37.9`) | `aws --version` |
| Docker | 29.9.3 | observed | `docker --version` |
| uv (provides `uvx`) | 0.13.7 | observed | `uv --version` |
| Git Bash (hooks and scripts) | GNU bash 5.2.37 | observed; docs/agents.md section 5 names 5.2.37 as the reference bash | `bash --version` |
| GNU `timeout` (required by guard-dangerous.sh, rule R3-DEADLINE) | coreutils 8.32 | observed | `/usr/bin/timeout --version` |
| Git | 2.47.1.windows.1 | observed | `git --version` |
| MCP servers | `mcp-proxy-for-aws@1.7.0`, `awslabs.aws-documentation-mcp-server@1.2.2`, `hashicorp/terraform-mcp-server:1.3.0`; `github` is the hosted read-only endpoint (no version) | pinned in [.mcp.json](.mcp.json) | `/mcp` inside Claude Code lists the servers and their connection state |

Libraries (upickle, munit, AWS SDK, Hadoop, Spark, logback) are pinned in
[project/Versions.scala](project/Versions.scala) and are resolved by sbt, so they need no separate
check. The two in-session checks (`/model`, `/mcp`) were not replayed, because this pass ran as a
subagent without an interactive prompt; every other check command was replayed on 2026-11-30 with
the output shown.

### 1. Prepare and start Claude Code

1. Clone the repository and check out the submitted tag (`<FINAL TAG>`). Confirm `git status` is clean.
2. Install the local software above, plus `uv` and Docker for the MCP servers.
3. Export only the environment variable names the MCP servers need (`SCHOLARCHAIN_GITHUB_READONLY_PAT`,
   optionally `SCHOLARCHAIN_AWS_READONLY_PROFILE` and `AWS_REGION`), and run
   `aws sso login --sso-session scholarchain` if AWS reads are needed.
4. Start Claude Code from the repository root (`claude`). Approve each project MCP server when asked
   (docs/agents.md section 9). The main session is the orchestrator; it has no agent file.
5. Confirm the session loaded `CLAUDE.md` and `docs/agents.md` (CLAUDE.md imports docs/agents.md).

Not replayed by documentation-engineer (it ran inside an existing session).

### 2. Validate the agent system

```bash
bash .claude/hooks/validate-agent-files.sh
```

Replayed 2026-11-29: exit 0, 103 `PASS` lines, 0 `FAIL`, final line `RESULT: PASS`. It checks agent
frontmatter and tool fences, hook wiring, settings, MCP posture, command files, and floor invariants
(for example "guard blocks terraform apply/destroy"). `bash scripts/check.sh` runs it as step 1.

To see a hook block a probe without running anything dangerous, feed the guard a hook-input file (the
guard only reads it). The exact commands are in [docs/demo-script.md item 4](docs/demo-script.md#4-a-dangerous-command-hook-safely-blocking-a-probe).
Replayed 2026-11-29: a `terraform ... destroy` probe was refused with
`BLOCKED by guard-dangerous: 'terraform apply' and 'terraform destroy' are denied for every agent (floor invariant)`
and exit 2; a `git status` probe exited 0.

### 3. Invoke each agent through the orchestrator

Give the orchestrator a work order that names the agent, for example "Use the hadoop-engineer agent
to ...". The orchestrator delegates through the Agent tool; subagents never invoke each other. Use
the example instructions in the [agent catalog](#agent-catalog), which also lists each agent's
verification command and report fields. The frozen slash commands map to agents and gates: `/deploy`,
`/rollback`, and `/run-pipeline` (deploy-engineer), `/experiment` (experiment-engineer), `/incident`
(incident-responder); see `.claude/commands/*.md`. Each agent returns the section-11 report; the
orchestrator saves it under `docs/agent-runs/phase-NN/`. Not replayed by documentation-engineer.

### 4. Replay one bounded phase

Recommended: Phase 10 (REST services) or Phase 11 (adversarial tests), because they need no AWS.

1. Create a branch from the parent of the phase's accepted commit. The Phase 10 accepted commit is in
   `docs/agent-runs/phase-10/commit.txt` (`f78fb62...`); its parent is `67c13e0`:
   `git switch -c replay-phase-10 67c13e0`.
   That file holds the SHA followed by a space and no newline, so strip whitespace when reading it:
   `git switch -c replay-phase-10 "$(tr -d '[:space:]' < docs/agent-runs/phase-10/commit.txt)^"`.
   Replayed 2026-11-29 with `git rev-parse`: `f78fb62` resolves to
   `f78fb622cce39973cfb22070ae3809f266500f10`; `67c13e0` and the stripped `commit.txt` form with `^`
   both resolve to `67c13e04f719c4f587818077f9b51e788986f89d`. The `git switch` itself was not run.
   (`docs/agent-runs/phase-09/commit.txt` is empty; phases 05-09 were fast-tracked, see
   [docs/agent-runs/fast-track-phases-05-09.md](docs/agent-runs/fast-track-phases-05-09.md).)
2. Paste `docs/agent-runs/phase-10/prompt.md` to the orchestrator as the work order.
3. Let it delegate to service-engineer, then test-engineer, then code-reviewer, with repair loops as
   needed (docs/agents.md section 1).
4. Record the reports in a scratch directory, never over the archived `docs/agent-runs/`.

Not replayed by documentation-engineer beyond the `git rev-parse` checks.

### 5. Run the test and review gates

```bash
sbt check                                   # definition of done; the Stop hook requires it
bash scripts/check.sh                       # all non-cloud gates in one run
```

Then ask the orchestrator: "Use test-engineer to run the full suite and report exact counts" and
"Use code-reviewer to review the diff". A phase is accepted only after code-reviewer returns
`VERDICT: APPROVE` and the human writes `human-gate.md`. `sbt check` was replayed on 2026-11-29 (793
tests, 0 failed, 2 skipped); at commit `4d50bb1` it reports 805 tests, 0 failed, 2 skipped (not
replayed by documentation-engineer; [test totals at 4d50bb1](#test-totals-at-commit-4d50bb1)). See
the build table for `scripts/check.sh`.

### 6. Compare reproduced evidence with the archived run

| Compare | Reproduced | Archived |
|---|---|---|
| Changed files | `git diff --stat 67c13e0..HEAD` on your branch | `git show --stat f78fb62` |
| Test counts | your test-engineer report and `sbt check` output | [docs/agent-runs/phase-10/](docs/agent-runs/phase-10/agent-report.md) and [phase-11/](docs/agent-runs/phase-11/) reports |
| Review verdicts and findings | your code-reviewer report | [docs/agent-runs/phase-10/review-01.md](docs/agent-runs/phase-10/review-01.md) to `review-03.md`, [repair-01.md](docs/agent-runs/phase-10/repair-01.md) |
| Human decisions | none (the grader is not the human architect) | [docs/agent-runs/phase-10/human-gate.md](docs/agent-runs/phase-10/human-gate.md) |

Agent output is not deterministic, so compare behavior (routes, status codes, test counts, verdicts),
not text. Differences are findings to report, not failures to hide.

## Known limitations

Measured facts first, each with its source. Interpretation is limited to naming the affected
requirement.

**The runtime ran in fixture mode only.** The deployed API serves the synthetic `LocalFixture`
release (7 researchers) and reads no data store (release manifest section 2, `service.started`
event). The `aws` runtime mode was not built: the release loader, the Neptune client and live graph
store, the SQS adapter, the worker and load-release subcommands, the Bedrock embedder and synthesis
client, S3 Vectors retrieval in aws mode, and a JSON-lines copy of the Part B export are missing
([ext-plan8-infra-engineer.md](docs/agent-runs/phase-15/ext-plan8-infra-engineer.md), "PART 0
inventory"; [results-summary limitation 1](experiments/phase-15/results-summary.md#limitations)).
As a result:

- **Neptune was not exercised.** No cluster exists (`enable_neptune` off; inventory section 4), no
  graph was loaded, and the services compose `UnavailableGraphStore` in aws mode. Minimum acceptance
  criterion 5 ("The graph is loaded into Neptune") is not met.
- **S3 Vectors was not exercised.** The vector bucket and 5 indexes exist (inventory section 6), but
  no embedding was generated, written, or queried. Experiment C was NOT RUN. Retrieval was evaluated
  offline only, on a 12-question fixture with a fake embedder ([evaluation.md section 3](docs/evaluation.md#3-retrieval)).
  Criterion 7 is not met.
- **No graph plus vector RAG workflow ran in the deployed services.** `AwsComposition` leaves
  `semantic = None`, and live experiment E was NOT RUN. Criterion 8 is not met.
- **No LLM answer was produced.** Synthesis is `TemplateSynthesizer` (`template-synthesizer-v1`); no
  generation or embedding model was called (release manifest section 6). Criterion 9 is not met.
- **DynamoDB holds no run or query state.** The 5 tables exist with an item-count estimate of 0
  (inventory section 5). Query and idempotency records are in memory per api task, and they did not
  survive a task replacement (F3b, results-summary). Criterion 6 ("Operational state is stored in
  DynamoDB") is not met in practice.
- F5 (retry and dead-letter) was NOT RUN: no SQS adapter or worker exists.

Other limitations and negative results:

- **Enrichment datasets are synthetic.** Only DBLP is real data (the 9520-record extract
  `dblp-real-10k`). The OpenAlex, Crossref, arXiv, and OpenCitations inputs of every EMR run were the
  committed samples, which the manifest describes as "synthetic records authored for ScholarChain"
  ([datasets/dataset-manifest.yaml](datasets/dataset-manifest.yaml), `sample_policy`; results-summary,
  "source-normalize (the synthetic side sources): 17 in"). Criterion 2 (three additional real datasets
  linked) is not met.
- **Bounded data, not the full corpus.** 9520 DBLP records (4.9 MB), years 2015-2025 and selected venues.
- **Two ECS services from one image** (`api`, `worker`; worker desired 0), not the three independently
  deployable services the baseline asks for.
- **Entity resolution is precise but conservative.** Gold set (n=48): precision 0.889, recall 0.348,
  half of the pairs unresolved, every probabilistic pair unresolved; LLM adjudication n=0. On real data
  73 % of candidates are unresolved, with no labels ([evaluation.md section 1](docs/evaluation.md#1-entity-resolution)).
- **Answer quality is partial.** Fixture checks with a template synthesizer; the Phase 09 benchmark was
  written alongside the pipeline (later spot-checked); the human rubric has one rater, n=10, usefulness
  mean 3.1 and clarity mean 2.3 ([evaluation.md section 4](docs/evaluation.md#4-answer-quality)).
- **Query load measures the rate limiter.** One key at 2 req/s with burst 10 capped 2xx throughput at
  2.0 req/s at 1, 3, 5, and 10 clients; most extra requests were 429; 0 5xx. Levels are 1/3/5/10, not
  the specification's 1/10/50/100 ([evaluation.md section 5](docs/evaluation.md#5-performance-and-elasticity)).
- **Elasticity is EMR only.** Scale-out and scale-in were measured for EMR managed scaling (B on
  sample-v1 and B-real attempt 2). There was one api task, so no ECS service scaling. No B0 control
  run. One run per configuration, so no confidence intervals. Metrics are at 5-minute resolution.
- **Failed and negative runs, kept:** A hadoop attempts 1-4 FAILED before any job ran; F1 FAILED SAFELY
  from an unintended cause (Scala 2.12 runtime mismatch); the F1 rerun FAILED SAFELY at the missing
  schema version, so rejection of the missing graph keys is not observed; Part B attempt 1 FAILED (k-core
  cap 20); B-real attempt 1 FAILED in job 5 (AM exit 154, cause attributed by timing only); F3b attempt
  1 FAILED (key unset). F2 is not shown as a recovery.
- **Spark on EMR needs the Scala 2.13 bootstrap.** The default EMR 7.14 Spark runtime is Scala 2.12, so
  the Scala 3 jars fail there (F1). The bootstrap installs Spark 3.5.8 for Scala 2.13. The k-core cap of
  200 is a heuristic, backed by the 3600 s step timeout.
- **Real-data path evidence is small:** 8 benchmark pairs (found 4, beyond depth 1, disconnected 2,
  endpoint missing 1). One accepted mention link dangles (1 of 30207).
- **Explain was not observed live** (403 with the smoke key, by design).
- **Costs are estimates, not a total.** Itemized: about USD 4.02 (Phase 15 EMR runs, NAT window 1,
  and the Phase 16 Part B rerun, [g5-costs.tsv](experiments/phase-16/eval/derived/g5-costs.tsv)). Not
  in that figure: NAT window 2, at most about USD 1.38 (at most 27.6 h at about USD 0.05/h until the
  NAT was deleted at 2026-11-29T01:13:34Z; data processing not measured), and costs that no evidence
  itemizes: ALB hours, 4 interface endpoints, the Fargate api task, Container Insights, S3, CloudWatch
  logs, KMS, the secret, and ECR storage. Nothing was checked against billing
  ([final report section 20](reports/final-report.md#20-cost-analysis)).
- **Run IDs were filled after the runs**, and some node-level times are not in the committed raw files
  (results-summary limitations 14 and 21).
- **Factory metrics are approximate** (regular-expression counts over condensed reports, [evaluation.md section 6](docs/evaluation.md#6-agentic-software-factory)).
- **Public HTTP listener** on the ALB (port 80, `0.0.0.0/0`), accepted for short fixture sessions only
  (Phase 14 human gate); no WAF. API key required for `/v1`.
- **Optional OpenSearch tier: not implemented.**
- **Embedding model pinned but never exercised:** until commit `4d50bb1` the Terraform embedding-model
  default (`amazon.nova-2-multimodal-embeddings-v1:0`) differed from the rag code
  (`amazon.titan-embed-text-v2:0`). `4d50bb1` aligned the rag constant with human decision D13, and
  `EmbeddingModelPinSuite` pins it to the Terraform defaults. The model has never been invoked, and
  its 1024 dimension rests on the phase-12 record ([docs/service-limits.md section 6](docs/service-limits.md#6-models-configured-never-exercised)).
- The two MINOR findings of [Phase 16 review 1](docs/agent-runs/phase-16/review-01.md) (owner
  spark-engineer) stay open as known issues: the pairs-file pin test checks shape rather than the pair
  IDs or a hash, and `PathPairSelection.render()` hardcodes two comment strings (Phase 17 prompt,
  "Phase 17 additions").
- Guard residual risks RR-01 to RR-15 (docs/agents.md sections 7b and 9).
- The full lists: [results-summary limitations 1-23](experiments/phase-15/results-summary.md#limitations)
  and the threats to validity in each section of [docs/evaluation.md](docs/evaluation.md).

## Deliverable index

| ID | Deliverable | Location | Status |
|---|---|---|---|
| D01 | Private Git repository | `<REPOSITORY URL>`, tag `<FINAL TAG>`, commit `<FINAL COMMIT SHA>` | placeholders for the human |
| D02 | Agentic constitution | [CLAUDE.md](CLAUDE.md), [docs/agents.md](docs/agents.md), [.claude/agents/](.claude/agents/), [.claude/settings.json](.claude/settings.json), [.claude/hooks/](.claude/hooks/), [.claude/commands/](.claude/commands/), [.mcp.json](.mcp.json), version ledger [project/Versions.scala](project/Versions.scala), invocation: [agent catalog](#agent-catalog) | present; validator replayed (`RESULT: PASS`) |
| D03 | Agent run evidence | [docs/agent-runs/](docs/agent-runs/) (phases 00-17: prompts, reports, reviews, repairs, `human-gate.md`, `commit.txt`; fast-track record for 05-09) | present; Phase 17 records are under [docs/agent-runs/phase-17/](docs/agent-runs/phase-17/prompt.md); the final review is pending |
| D04 | Deterministic build | [build.sbt](build.sbt), [project/](project/), [.scalafmt.conf](.scalafmt.conf), `sbt check` | present; `sbt check` replayed 2026-11-29 (793 tests, 0 failed); at `4d50bb1`: 805 tests, 0 failed, 2 skipped, not replayed ([test totals at 4d50bb1](#test-totals-at-commit-4d50bb1)); `sbt -batch clean check` from a clean clone at `ca15304`: `[success]` in 492 s, 793 tests, 791 passed, 2 skipped, 0 failed, 0 errors ([clean-checkout-check.md](docs/agent-runs/phase-17/clean-checkout-check.md); the human's run) |
| D05 | Dataset package | [datasets/dataset-manifest.yaml](datasets/dataset-manifest.yaml), [datasets/schemas/](datasets/schemas/), [datasets/samples/](datasets/samples/SHA256SUMS), [datasets/input-sets/](datasets/input-sets/dblp-real-10k.tsv), [datasets/scripts/](datasets/scripts/) | present; enrichment samples are synthetic |
| D06 | Hadoop package | [modules/hadoop/](modules/hadoop/), [tests/contracts/.../hadoop](tests/contracts/src/test/scala/edu/uic/cs441/scholarchain/tests/hadoop/), [scripts/run-bounded-pipeline.sh](scripts/run-bounded-pipeline.sh), EMR records and counters in [reports/deployments/phase-15/](reports/deployments/phase-15/A-real-hadoop-attempt1.record) | present |
| D07 | Entity-resolution package | [modules/entity-resolution/](modules/entity-resolution/), gold-set evaluation [evaluation.md section 1](docs/evaluation.md#1-entity-resolution) | present; LLM adjudication not exercised (n=0) |
| D08 | Spark package | [modules/spark/](modules/spark/), bounded run results in [reports/deployments/phase-15/](reports/deployments/phase-15/A-real-spark-part-b-attempt2.record) and [phase-16/](reports/deployments/phase-16/P16-spark-part-b-real-pairs.record) | present |
| D09 | Storage package | [modules/storage/](modules/storage/) (S3, DynamoDB, S3 Vectors, Neptune bulk-load files) | code present; no loader entrypoint; Neptune, DynamoDB, S3 Vectors never loaded; OpenSearch not implemented |
| D10 | Runtime collaboration-analysis package | [modules/rag/](modules/rag/), [prompts/](prompts/) | present; fixture only; no LLM or live vector retrieval |
| D11 | Microservices package | [modules/services/](modules/services/), [docs/api-reference.md](docs/api-reference.md) | present; two ECS services from one image |
| D12 | Terraform package | [infra/terraform/](infra/terraform/), final plan "No changes" and checkov 594/0/48 in [docs/agent-runs/phase-17/](docs/agent-runs/phase-17/step2-final-infra-infra-engineer.md) | present |
| D13 | Reproducibility automation | [scripts/](scripts/) (check, package, plan, deploy, smoke-test, run-bounded-pipeline, run-experiment, archive-evidence, rollback, cleanup); no CI workflow (`.github/workflows/` absent) | present |
| D14 | Deployment package | [release manifest](reports/releases/phase-17-final/manifest.md) (commit, image digest, task revisions, plan, datasets, run IDs, versions, checksums), [addendum 01](reports/releases/phase-17-final/manifest-addendum-01-smoke.md), [Phase 17 smoke record](reports/deployments/phase-17/smoke-record-dev.md), [Phase 14 deployment](reports/deployments/2026-11-24-dev-phase-14.md) | present; rollback never exercised against dev |
| D15 | Experiment package | [experiments/phase-15/](experiments/phase-15/results-summary.md) (manifests, plots, tools), [experiments/results/](experiments/results/) (sealed runs), [load-tests/](load-tests/), [experiments/phase-16/](experiments/phase-16/eval/results.md) | present; C, live E, F5, B0 NOT RUN |
| D16 | Evaluation package | [docs/evaluation.md](docs/evaluation.md), [docs/evaluation/factory.md](docs/evaluation/factory.md) | present; retrieval fixture only, answer quality partial |
| D17 | Documentation package | this README, [architecture](docs/architecture.md), [data lineage](docs/data-lineage.md), [threat model](docs/threat-model.md), [service limits](docs/service-limits.md), [runbook](docs/runbook.md), [evaluation](docs/evaluation.md), [API reference](docs/api-reference.md), [demo script](docs/demo-script.md) | present |
| D18 | Final report | [reports/final-report.md](reports/final-report.md) | present (written 2026-11-29; pending the final review) |
| D19 | Demonstration video | `<DEMO VIDEO LINK>` | pending: recorded by the human after the documentation pass ([script](docs/demo-script.md)) |
| D20 | Cleanup evidence | before: [inventory-before-cleanup-dev.txt](docs/agent-runs/phase-17/inventory-before-cleanup-dev.txt), [cleanup-dryrun-dev.log](docs/agent-runs/phase-17/cleanup-dryrun-dev.log); after: [inventory-after-cleanup-dev.txt](docs/agent-runs/phase-17/inventory-after-cleanup-dev.txt); retained-state explanation in [runbook section 6](docs/runbook.md#6-cleanup) | present: cleanup run by the human on 2026-12-15; no evidence archive was made before cleanup |

## Replay record

documentation-engineer, 2026-11-29, in the working tree (not a clean clone), whose content equals HEAD
`135c703`. Raw outputs were kept in the session scratchpad and are not archived; the
commands below can be rerun by anyone.

| Command | Observed |
|---|---|
| `bash .claude/hooks/validate-agent-files.sh` | exit 0; 103 `PASS`, 0 `FAIL`; `RESULT: PASS` |
| `sbt -batch check` | exit 0; 793 tests, 0 failed, 0 errors, 2 skipped; 370 s |
| `sbt -batch "contractTests/testOnly *RagGroundingSuite"` | exit 0; `Passed: Total 16, Failed 0, Errors 0` |
| `bash datasets/scripts/validate-datasets.sh` | `RESULT PASS passed=382 failed=0 warnings=7` |
| `bash datasets/scripts/record-sample-checksums.sh --check` | `result=ok files=7` |
| `bash experiments/phase-15/tools/make-plots.sh --check` | `RESULT status=REPRODUCED` |
| `python -I -B experiments/phase-16/eval/tools/derive.py --check` | `RESULT status=REPRODUCED files=21` |
| `sha256sum -c` in `experiments/phase-16/eval/raw/` and on `human-inputs.SHA256SUMS` | 8 of 8 OK; ratings file OK |
| `sha256sum -c SHA256SUMS` and `SHA256SUMS-addendum-01` in `reports/releases/phase-17-final/` | `manifest.md: OK`, `manifest-addendum-01-smoke.md: OK` |
| `sha256sum -c SHA256SUMS` in `reports/deployments/phase-17/` | 6 of 6 OK |
| guard probe (`bash .claude/hooks/guard-dangerous.sh < probe.json`) | terraform destroy probe: blocked, exit 2; `git status` probe: exit 0 |
| `git rev-parse` on the Phase 10 revisions | as quoted in "Replay one bounded phase" |
| `bash scripts/check.sh --skip-sbt` | steps 1-7 and 9 OK, step 8 (sbt) SKIPPED; `RESULT status=INCOMPLETE git_sha=135c70366e25c04d7e7634307af36ff87408caf8 failed=none skipped=8`; exit 3 |

Not replayed by documentation-engineer: every cloud command (plan, deploy, smoke test, rollback,
pipeline, experiments, cleanup). Those cite the Phase 14 to 17 records above. The 370 s duration
depends on the machine and its load; it is not a performance result.

### Replay of 2026-11-30: catalog verification commands and tool checks

documentation-engineer, 2026-11-30. The sbt commands ran with `-batch` in a fresh local clone of
HEAD `39d3e0f` in the session scratchpad, because the working tree held other agents' uncommitted
changes and another sbt process held the working tree's sbt server lock. Several commands ran in one
sbt invocation, in the order listed; each row is one command's own summary line. Raw logs stayed in
the scratchpad and are not archived.

| Command (catalog entry) | Observed |
|---|---|
| `sbt "core/test"` (domain-engineer) | `Passed: Total 160, Failed 0, Errors 0` |
| `sbt "hadoop/test"` (hadoop-engineer), first run | FAILED: `Failed: Total 83, Failed 1, Errors 0, Passed 82`; `SourcePipelineSuite` "part B jobs run locally over the committed samples, bounded, deterministic, idempotent" hit the 600 s test timeout after 879 s (`java.util.concurrent.TimeoutException`), while other sbt processes were running on the same machine; total 923 s |
| `sbt "hadoop/test"`, rerun in the same clone about 23 minutes after the first run ended, with no file changed in the clone | `Passed: Total 83, Failed 0, Errors 0`; total 41 s |
| `sbt "hadoop/testOnly *LocalPipelineSuite"` | `Passed: Total 2, Failed 0, Errors 0` |
| `sbt "entityResolution/test"` | `Passed: Total 63, Failed 0, Errors 0` |
| `sbt "entityResolution/testOnly *EvaluatorSuite *GoldWorksheetSuite"` | `Passed: Total 8, Failed 0, Errors 0` |
| `sbt "entityResolution/runMain ...WorksheetEvalMain ..."` | not replayed: guard-dangerous.sh blocked it (`sbt 'runmain' is blocked for every agent`). The human's run is the archived evidence |
| `sbt "sparkAnalytics/test"` | `Passed: Total 60, Failed 0, Errors 0` |
| `sbt "storage/test"` | `Passed: Total 73, Failed 0, Errors 0, Passed 71, Skipped 2` (the two `AwsIntegrationSuite` live tests) |
| `sbt "rag/test"` | `Passed: Total 93, Failed 0, Errors 0` |
| `sbt "rag/testOnly *RetrievalBenchmarkSuite *GraphRagBenchmarkSuite"` | `Passed: Total 27, Failed 0, Errors 0` |
| `sbt "services/test"` | `Passed: Total 70, Failed 0, Errors 0` |
| `sbt "contractTests/testOnly *Hadoop*"` | `Passed: Total 43, Failed 0, Errors 0` |
| `sbt "contractTests/testOnly *GraphAnalyticsSuite *IdentityVetoEndToEndSuite"` | `Passed: Total 22, Failed 0, Errors 0` |
| `sbt "contractTests/testOnly *StorageFaultSuite *VectorIngestionSuite"` | `Passed: Total 22, Failed 0, Errors 0` |
| `sbt "contractTests/testOnly *RagGroundingSuite *PromptInjectionSuite"` | `Passed: Total 23, Failed 0, Errors 0` |
| `sbt "contractTests/testOnly *ApiContractSuite *ApiAdversarialSuite"` | `Passed: Total 31, Failed 0, Errors 0` |
| `sbt "contractTests/test"` (test-engineer) | `Passed: Total 191, Failed 0, Errors 0` |
| `bash .claude/hooks/validate-agent-files.sh` (working tree) | exit 0; 103 lines starting `PASS`, 0 `FAIL`; `RESULT: PASS` |
| `bash datasets/scripts/validate-datasets.sh` (working tree) | `RESULT PASS passed=382 failed=0 warnings=7` |
| `bash datasets/scripts/record-sample-checksums.sh --check` (working tree) | `STEP sample-checksums action=check result=ok files=7` |
| `bash -n scripts/smoke-test.sh`; `bash -n scripts/rollback.sh` | exit 0; exit 0 |
| `sha256sum -c SHA256SUMS` in `reports/deployments/phase-17/` | 6 of 6 OK |
| `bash experiments/phase-15/tools/make-plots.sh --check` | `RESULT status=REPRODUCED` |
| `python -I -B experiments/phase-16/eval/tools/derive.py --check` | `RESULT status=REPRODUCED files=21` |
| `grep -rn "^VERDICT:" docs/agent-runs/phase-17` | 2 lines: `review-01.md:5: VERDICT: REQUEST_CHANGES (3 MAJOR, 3 MINOR)`, `review-02.md:5: VERDICT: APPROVE. ...` |
| `git status --short`; `git diff --stat` | ran; the output lists the uncommitted work of several agents at that moment, so it is not reproduced here |
| tool checks in [Tool versions and availability checks](#tool-versions-and-availability-checks) | outputs as quoted in that table |

Not replayed on 2026-11-30: `sbt check` in the clean clone (the per-module rows above add up to
the same 793 tests as the 2026-11-29 replay, 160 + 83 + 63 + 60 + 73 + 93 + 70 + 191, with 2
skipped), and `bash scripts/check.sh --skip-sbt` (last replayed 2026-11-29, table above).
Interpretation of the first `hadoop/test` failure, not proven: the rerun passed in 41 s, so the
timeout most likely came from machine load, not from the code. The `SourcePipelineSuite` local
Part B run can exceed its 600 s timeout on a loaded machine (compare residual RR-12 for the guard).

### Test totals at commit 4d50bb1

Not replayed by documentation-engineer. Commit `4d50bb1` (2026-11-30) added HADOOP-08 (DBLP `person`
records and DTD-undeclared top-level elements are counted and rejected) and pinned the rag embedding
model (`EmbeddingModelPinSuite`). The orchestrator reported its `sbt check` before that commit as
805 tests, 0 failed, 2 skipped. Evidence:

- The marker `.claude/.last-test-run` read `sbt check: all tests passed at
  2026-11-30T22:18:25.563025800Z`, three minutes before the commit time of `4d50bb1`
  (2026-11-30T22:21:30Z).
- documentation-engineer re-derived the totals from the JUnit XML reports that run left under
  `modules/*/target/test-reports/` and `tests/contracts/target/test-reports/` (timestamps 2026-11-30
  16:09 to 16:18, UTC-6). Two stale core reports from 2026-10-18 (`TmpGoldenGenSuite`,
  `TmpGoldenWriterSuite`, which no longer exist in the source tree) were left out.
- The difference from 793 can be checked in the committed source: `RecordTypeRejectSuite` (8 tests)
  and `RecordTypeRejectPipelineSuite` (1) under `modules/hadoop/src/test/`, and
  `EmbeddingModelPinSuite` (3) under `modules/rag/src/test/`.

| sbt project | Tests | Skipped | Change from 793 |
|---|---|---|---|
| core | 160 | 0 | |
| services | 70 | 0 | |
| storage | 73 | 2 (`AwsIntegrationSuite` live tests) | |
| rag | 96 | 0 | +3 (`EmbeddingModelPinSuite`) |
| entityResolution | 63 | 0 | |
| hadoop | 92 | 0 | +9 (`RecordTypeRejectSuite` 8, `RecordTypeRejectPipelineSuite` 1) |
| sparkAnalytics | 60 | 0 | |
| contractTests | 191 | 0 | |
| total | 805 (0 failures, 0 errors) | 2 | +12 |

Threats to validity: the marker and the XML reports are git-ignored build output. They are not
archived, and the next test run overwrites them. The timing fits a run on the `4d50bb1` tree but does
not prove that the working tree equaled it. To replay, check out `4d50bb1` and run `sbt check`. The
per-module rows in the 2026-11-30 replay above (hadoop 83, rag 93) were measured at `39d3e0f` and
stay as recorded.
