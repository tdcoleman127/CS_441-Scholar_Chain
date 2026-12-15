# ScholarChain final report

Author: `<STUDENT NAME>` (`<UIC EMAIL>`). Written by documentation-engineer on 2026-11-29 (UTC) from
repository state at HEAD `135c703` and the archived evidence. The human architect must review it.
Every number links to raw or derived evidence. Measured facts and interpretation are kept apart:
interpretation is labelled as such. Where a measurement does not exist, this report says so.

**Read this first.** The deployed runtime ran in fixture mode only. Amazon Neptune, Amazon S3 Vectors,
and live LLM answers were never exercised: aws mode was not built, and experiments C, live E, and F5
were NOT RUN. Measured against the specification's minimum acceptance criteria, 5, 7, 8, and 9 are not
met, 2 and 6 are not met in substance, and several others are only partly met (section 23). The batch
side (real DBLP through Hadoop, entity resolution, and Spark on EMR) and the agentic factory are the
parts that ran and were measured.

The structure follows the specification's
["Final report structure"](../docs/project-description.md#final-report-structure) (sections 1-25). The
Phase 17 work order's list maps onto it as follows: problem and motivation (1), architecture (4, 10-14),
implementation (7-15), agentic workflow (4-6, 19), experiments (17-18), results (8, 9, 17-19), costs
(20), failures (21), lessons (24), limitations (22-23).

## At a glance

| Area | Status | Evidence |
|---|---|---|
| Real DBLP processed on EMR | 9520 records (dblp 2026-10-03 extract), Hadoop, ER, Spark Part A and B all COMPLETED | [results-summary, A-real](../experiments/phase-15/results-summary.md#a-real-end-to-end-on-emr-on-real-dblp-data-dblp-real-10k) |
| Graph on real data | 23150 researchers, 36594 edges, 5209 components; 0 dangling, 0 duplicate edges | [evaluation.md section 2](../docs/evaluation.md#2-graph-correctness) |
| Elasticity | EMR scale-out and scale-in observed on real data (B-real attempt 2) | [results-summary, B-real](../experiments/phase-15/results-summary.md#b-real-elasticity-on-real-data-dblp-real-10k-burst-profile) |
| Entity resolution | gold set n=48: precision 0.889, recall 0.348 | [evaluation.md section 1](../docs/evaluation.md#1-entity-resolution) |
| Deployed API | fixture mode; final smoke test PASSED 9 of 9 | [smoke record](deployments/phase-17/smoke-record-dev.md) |
| Neptune, S3 Vectors, LLM, live retrieval | not exercised | section 23 |
| Build and tests | `sbt check` exit 0, 793 tests, 0 failed, 2 skipped (replayed 2026-11-29). At commit `4d50bb1`: 805 tests, 0 failed, 2 skipped (the orchestrator's run, not replayed by documentation-engineer) | [README replay record](../README.md#replay-record); [test totals at 4d50bb1](../README.md#test-totals-at-commit-4d50bb1) |
| Infrastructure | final plan "No changes"; checkov 594 passed, 0 failed, 48 skipped | [Phase 17 step 2](../docs/agent-runs/phase-17/step2-final-infra-infra-engineer.md) |
| Estimated spend | about USD 4.02 itemized, plus items not itemized (section 20) | [g5-costs.tsv](../experiments/phase-16/eval/derived/g5-costs.tsv) |

## 1. Problem and motivation

The specification's central question is which researchers collaborate with the largest and most
diverse sets of coauthors, how strongly researchers are connected through direct and indirect
coauthorship, and which researchers bridge otherwise separate communities
([project description, "Required final capability"](../docs/project-description.md#required-final-capability)).
Answering it needs a graph built from overlapping bibliographic sources. The same person appears under
different spellings and identifiers, the same paper appears in several datasets, and a language model
asked directly will invent collaborations.

ScholarChain's approach: parse the sources at scale with Hadoop MapReduce, resolve researchers
conservatively (abstain rather than merge wrongly), build a temporal weighted coauthorship graph with
Spark, and answer questions through a REST API whose every claim cites evidence and passes a
deterministic verifier. A claim that cannot be verified is labelled unsupported, or the runtime
abstains. A second motivation, set by the course, is the process: the whole system was to be built by
Claude Code subagents under a written constitution and human gates, with an audit trail that a grader
can replay.

## 2. The three collaboration research questions and required metrics

1. **Breadth and team size.** Per researcher: publications P, distinct coauthors C, coauthor occurrences
   T, average coauthors per paper A, maximum coauthors on one paper M, weighted degree W, and the paper
   that produced M.
2. **Connectivity.** Direct collaborators, shortest coauthorship paths d(u,v), component membership and
   size.
3. **Bridges.** A documented community assignment, at least one bridge measure, and k-core or coreness.

What was built and measured, on the real extract:

| Metric family | Implementation | Real-data result | Evidence |
|---|---|---|---|
| P, C, W, A, M, team-paper IDs | Spark Part A (`modules/spark/.../PartA.scala`) | 23150 researchers; maximum distinct coauthors 163; maximum joint publications on one edge 12 | [results-summary, A-real item 3](../experiments/phase-15/results-summary.md#a-real-end-to-end-on-emr-on-real-dblp-data-dblp-real-10k) |
| Components | `ConnectedComponents.scala` | 5209 components, largest 7948, 795 singletons, 16 iterations | same |
| Shortest paths | bounded BFS in Part B, depth at most 4 | 8 real pairs: found 4, beyond depth 1, disconnected 2, endpoint missing 1 | [evaluation.md section 2](../docs/evaluation.md#2-graph-correctness) |
| Communities | label propagation | 7233 communities (largest 74, 815 singletons), converged in 7 iterations | [P16 step 2](../docs/agent-runs/phase-16/step2-part-b-real-pairs-deploy-engineer.md) |
| Bridge measure | `crossCommunityDegree` and `distinctCommunitiesTouched` per researcher (`GraphAlgorithms.scala`, object `Bridges`); 7381 cross-community edges | same |
| k-core | peeling, cap 200 rounds | 44 rounds, maximum coreness 12 | [results-summary, A-real item 5](../experiments/phase-15/results-summary.md#a-real-end-to-end-on-emr-on-real-dblp-data-dblp-real-10k) |

Not delivered: betweenness centrality and participation coefficient (the cross-community measures above
are the documented substitute); per-window temporal comparisons (every run used one window,
2015-2025, from `modules/spark/conf/bounded-dev.conf`); topic, venue, and institution filters at
runtime (the API returns 422 `UNSUPPORTED_CONSTRAINT`, [api-reference.md](../docs/api-reference.md#post-v1query)).

## 3. Dataset selection and licenses

From [datasets/dataset-manifest.yaml](../datasets/dataset-manifest.yaml):

| Dataset | License (manifest) | Use |
|---|---|---|
| DBLP | CC0-1.0 | real data: the extract `dblp-real-10k` (9520 inproceedings records, release 2026-10-03, upstream md5 `cbd32910...ea00`, years 2015-2025, venue prefixes file) plus synthetic samples |
| OpenAlex | CC0-1.0 | synthetic committed sample only |
| Crossref | facts, no known copyright; CC0 for Crossref-generated data; abstracts excluded | synthetic committed sample only |
| OpenCitations | CC0-1.0 | synthetic committed sample only |
| arXiv | CC0-1.0, metadata only | synthetic committed sample only |
| ORCID | excluded as a bulk dataset (privacy of personal profiles; human decision HD-03-01); iDs used only when DBLP, OpenAlex, or Crossref carry them | linkage key |
| Semantic Scholar | excluded (API license terms; HD-03-05) | none |
| Papers with Code | excluded (no verifiable dump or license page on 2026-10-18) | none |

The committed samples are "synthetic records authored for ScholarChain and dedicated to the public
domain (CC0-1.0)" (manifest `sample_policy`). Every EMR run, including the real-data chain, used those
samples for the four enrichment sources. So only DBLP is real data in this project (section 23). Sample
checksums verify: `bash datasets/scripts/record-sample-checksums.sh --check` gives `result=ok files=7`
(replayed 2026-11-29). Snapshot and input-set hashes are in the
[release manifest, section 4](releases/phase-17-final/manifest.md).

## 4. Agentic software factory architecture

The main Claude Code session is the orchestrator. It routes work orders to 18 subagents
(`.claude/agents/*.md`), reads their reports, and never does specialist work itself
([docs/agents.md](../docs/agents.md) section 1). Subagents cannot invoke each other: no agent has the
Agent or Task tool, and the validator rejects one that does. Hooks in `.claude/settings.json` enforce
the rules mechanically:

- `guard-ownership.sh` blocks Write and Edit outside the caller's owned paths;
- `guard-dangerous.sh` blocks `terraform apply` and `destroy`, mutating AWS calls, secret reads, force
  pushes, operational scripts run by the wrong agent, and Bash writes to protected paths, and it fails
  closed (rules R3-LENCAP and R3-DEADLINE bound its own run time);
- `verify-tests-ran.sh` (Stop hook) refuses to end a session whose Scala sources changed after the last
  `sbt check` marker;
- `validate-agent-files.sh` checks the whole factory. It was replayed on 2026-11-29: 103 PASS, 0 FAIL,
  `RESULT: PASS`.

A live probe of the guard (a hook-input file asking for `terraform ... destroy`) was refused with exit 2
on 2026-11-29 ([demo script item 4](../docs/demo-script.md#4-a-dangerous-command-hook-safely-blocking-a-probe)).
MCP servers are read-only by design (GitHub read-only endpoint, Terraform registry, AWS documentation,
and the AWS MCP proxy under a read-only IAM role, docs/agents.md section 9). Design rationale
(interpretation): moving enforcement out of prompts and into hooks means a confused or adversarial agent
meets a refusal, not a request to behave.

## 5. Authority and ownership design

Every path has exactly one owning agent (docs/agents.md section 4), with one ratified split:
`project/Versions.scala`, where dependency-updater may change version strings only. Constitutional files
(CLAUDE.md, docs/agents.md, `.claude/**`, `.mcp.json`) change only through factory-engineer proposals
that the human ratifies. Cloud changes go only through Terraform plans that the human applies.
Operational scripts are mapped to named runners and the single approved environment `dev`
(section 7). The agent catalog with each agent's paths, tools, and verification command is in the
[README](../README.md#agent-catalog).

Measured (phases 00-14, [factory.md section 2.5](../docs/evaluation/factory.md#25-ownership-events)):
1 ownership hook block (a worktree path, fail closed) and 4 reviewer findings about ownership or
boundaries, each routed to its owner. The 9 reviews that checked ownership found no violation. Known
limit: Bash writes are not checked against the ownership map except for protected paths (docs/agents.md
section 4, "Enforcement limits"; residual risks RR-01 to RR-15).

## 6. Human gates and repair loops

Each phase directory under [docs/agent-runs/](../docs/agent-runs/) holds the human's `prompt.md`, agent
reports, reviews, repairs, the human's `human-gate.md`, and `commit.txt`. The specification asks the
report to separate four kinds of work. The table is built from the records. The counts are approximate:
the Phase 16 G6 metrics were produced by regular-expression rules over condensed orchestrator reports
([evaluation.md section 6](../docs/evaluation.md#6-agentic-software-factory)).

| Kind | Measure or examples | Evidence |
|---|---|---|
| Agent-generated, accepted without code change | 14 of 28 review cycles were first-pass APPROVE (G6, phases to 16). In phases 00-14: 12 of 33 agent work units passed first time; only phase 02 had no repair loop at all | [g6-totals.tsv](../experiments/phase-16/eval/derived/g6-totals.tsv); [factory.md 2.1-2.2](../docs/evaluation/factory.md#21-per-phase) |
| Agent-generated, repaired by another agent | 23 REQUEST_CHANGES verdicts (G6). Examples: Phase 15 [repair 6](../docs/agent-runs/phase-15/repair-06-infra-engineer.md) after [review 16](../docs/agent-runs/phase-15/review-16.md) (k-core cap); Phase 10 [repair-01](../docs/agent-runs/phase-10/repair-01.md); Phase 11 red tests fixed by five module owners; Phase 16 review-2 findings 1-2 repaired by documentation-engineer. Reviewer finding lines: critical 23, major 38, medium 5, minor 124 (lines, not deduplicated findings) | [g6-severity.tsv](../experiments/phase-16/eval/derived/g6-severity.tsv); [phase-16 review 2](../docs/agent-runs/phase-16/review-02.md) |
| Agent-generated, manually edited | 0 artifacts needed substantial human rewrite (rule R9). Disclosed small edits: phase 01 file modes and `core.autocrlf`; phase 03 `git apply` of amendment patches and removal of dataset-script allow rules from settings.json; phase 15 the human redacted the account ID from one record's `steps=` field (script defect, then fixed), and restored a gold-set raw file from git after an accidental overwrite | [factory.md 2.7-2.8](../docs/evaluation/factory.md#27-manual-interventions-as-listed-in-the-gates); [phase-15 human gate](../docs/agent-runs/phase-15/human-gate.md) |
| Human-authored prompts, labels, decisions, explanations | every phase work order (`prompt.md`) and every `human-gate.md` line; the 48 gold-set labels (one labeller); the 10 G4 answer ratings (one rater); Option A (fixture runtime), the cost bounds (USD 8 for Phase 15, 12 for the extension, 25 budget), and the NAT on and off decisions; every `terraform apply`, image push, deploy, and smoke run; the off-cluster entity-resolution runs (`ResolveMain`) and the path-pair selector run (`PathPairSelectionMain`), which the guard does not let agents launch | [phase-15 human gate](../docs/agent-runs/phase-15/human-gate.md); [phase-16 step 1](../docs/agent-runs/phase-16/step1-path-pairs-spark-engineer.md); [g4 ratings](../experiments/phase-16/eval/g4-human-ratings-v1-filled.csv) |

Other G6 counts: 12 BLOCKED-ON lines, 24 manual-intervention lines, and 61 guard-block lines
(overcounted: phase 01 alone has 40, mostly design text).

## 7. Hadoop pipeline

Seven MapReduce jobs in `modules/hadoop`, run as two EMR steps by `scripts/run-bounded-pipeline.sh`.
Step 1 (`DblpPipelineMain`) runs Job 1, DBLP extraction (records are never split across mappers), and
Job 6, publication teams and coauthor pairs. Step 2 (`SourcePipelineMain`) runs Job 2 (source
normalization), Job 3 (exact identifiers), Jobs 4+5 (blocking and candidate pairs, with blocks split
into bounded chunks), and Job 7 (graph export preparation). Rejected records go to a versioned reject
output with counters. Rationale (from the specification): a paper with n authors induces n(n-1)/2 pairs,
so pair expansion is the step that justifies distributed processing.

Real-data run (A-real, [record](deployments/phase-15/A-real-hadoop-attempt1.record), 1 primary + 2 core
m5.xlarge, steps 76.6 s and 200.1 s): dblp-extract 9520 in, 9520 accepted, 0 rejected; 28414
author-papers; 37436 pairs, OVERSIZE_TEAM 0; source-normalize 17 in, 11 accepted, 6 rejected (synthetic
side sources); 21899 exact-id keys, 1308 linked; 15554 blocks, 215511 candidates (largest block 104,
cap 500) ([results-summary](../experiments/phase-15/results-summary.md#a-real-end-to-end-on-emr-on-real-dblp-data-dblp-real-10k)).

## 8. Entity-resolution method and evaluation

Method: exact identifiers first, then deterministic rules, then probabilistic features
(er-features-v4), with policy er-policy-v5 (accept at 0.85 or above, reject below 0.55, unresolved in
between). Conflicting authoritative identifiers become conflict outputs, never silent merges. An LLM
adjudication schema exists in `modules/entity-resolution`, but no pair was adjudicated (n=0).

Results ([evaluation.md section 1](../docs/evaluation.md#1-entity-resolution)): on the gold set of 48
human-labelled hard pairs, precision 0.889 [0.565, 0.980], recall 0.348 [0.188, 0.551], F1 0.500; half
of the pairs unresolved, every probabilistic pair unresolved; 1 false positive. The best F1 in the
threshold sweep is 0.595 at accept 0.65-0.75. On real data (no labels): accepted 30500, conflict 1603,
rejected 25881, unresolved 157527 (73 %); 1305 of 23150 researchers merged.

Interpretation: the policy is precise but conservative. It rarely merges wrongly and leaves most
uncertain pairs unresolved, which matches the abstain-first design but leaves duplicates in the graph.

## 9. Spark coauthorship graph, metrics, paths, communities, bridges, and temporal analytics

Part A builds canonical researchers and consolidated undirected `COAUTHORED_WITH` edges with joint
counts, first and last years, and supporting works. It then computes metrics and components and checks
24 invariants. Part B computes communities, the bridge measure, k-core, and bounded paths with
evidence, writes a partitioned export with load manifests, and checks 15 invariants. Both refuse to
overwrite an existing run directory.

On EMR the Scala 3 jar failed on the default Scala 2.12 Spark runtime (F1: `NoSuchMethodError` at
PartA.scala:1220). The fix is a bootstrap action that installs Apache Spark 3.5.8 for Scala 2.13 after
verifying its SHA-512 (Phase 15 plan 8). Real-data results are in section 2's table. Integrity
([evaluation.md section 2](../docs/evaluation.md#2-graph-correctness)): 0 of 36594 edges dangling, 0
duplicates, every edge's support count equal to its joint count, and 29 audit checks at 0 in an
independent audit ([raw/g2-provenance-audit.txt](../experiments/phase-16/eval/raw/g2-provenance-audit.txt)).
The audit traces 20 sampled edges to DBLP keys. Stage shuffle totals: Part A read 270,761,048 B and
wrote 324,679,195 B, with 0 disk spill (results-summary limitation 11).

Temporal analytics: every edge carries first and last collaboration years, and metrics are computed
for a configured window. Only the 2015-2025 window was run, so no trend over time was measured.

## 10. Storage architecture

`modules/storage` has ports and adapters for S3 (curated exports), DynamoDB (five tables, keys `RUN#`,
`MENTION#`, `SESSION#`, `BUNDLE#`, `ARTIFACT#`, with conditional writes), Neptune (openCypher bulk-load
files), and S3 Vectors. They are covered by contract tests in `sbt check`. Terraform provisions the five
DynamoDB tables (on-demand, deletion protection on) and the vector bucket
([service-limits.md](../docs/service-limits.md#5-data-stores)).

Measured state: only S3 holds pipeline output. No loader entrypoint exists, no pipeline stage calls the
loaders, and the final inventory shows Neptune 0 clusters and the five DynamoDB tables with an
item-count estimate of 0 ([inventory](../docs/agent-runs/phase-17/inventory-before-cleanup-dev.txt),
sections 4-5; [data-lineage.md](../docs/data-lineage.md#gaps)).

## 11. S3 Vectors and optional OpenSearch design

Design: one vector bucket with five indexes (collaboration-community, collaboration-path,
paper-abstract, researcher-profile, topic-institution-summary), float32, dimension 1024, cosine
distance, KMS encryption, `textRef` non-filterable and pointing to text in S3
(`infra/terraform/modules/vectors/main.tf`). The client layer bounds PutVectors to 500 per batch and
topK to 1-30. Measured: the bucket and the five indexes exist; no embedding was generated and no vector
was written or queried. Embedding ingestion is not automated (`embedding_ingestion_command = []`), and
no Bedrock embedder exists (experiment C NOT RUN). Until commit `4d50bb1` (2026-11-30) the embedding
model was inconsistent: the Terraform default was `amazon.nova-2-multimodal-embeddings-v1:0`, while
the rag code named `amazon.titan-embed-text-v2:0`. Commit `4d50bb1` set the rag constant to the Nova
ID of human decision D13, and `EmbeddingModelPinSuite` pins the ID and the 1024 dimension to the
Terraform defaults. The model has still never been invoked, and the 1024 dimension rests on the
phase-12 record, not on a check made on 2026-11-30
([service-limits.md section 6](../docs/service-limits.md#6-models-configured-never-exercised)).
Optional OpenSearch tier: not implemented (no code or Terraform; inventory section 7).

## 12. Runtime collaboration-analysis agents

`modules/rag` implements a typed pipeline: a rule-based query planner (`query-planner-rules-v1`), a
researcher resolver, graph-fact retrieval followed by optional semantic context, a bounded evidence
bundle with content hashes (`rag-evidence-bundle-v3`), synthesis of typed claims, and the deterministic
claim verifier V1-V6 (`claim-verifier-rules-v1`), followed by an answer or an abstention. Claim text is
built from typed fields and never taken from retrieved text. Semantic-context IDs never count as
support. The deployed synthesizer is `TemplateSynthesizer`; a model prompt
(`prompts/answer-synthesis/v1/`) exists but is unused
([release manifest section 6](releases/phase-17-final/manifest.md)).

Results ([evaluation.md sections 3-4](../docs/evaluation.md#3-retrieval)):

- Fixture benchmark (template synthesizer): claim support 10/10, correct abstentions 6/6, false
  abstentions 0/7, injected contradictions caught 3/3.
- Retrieval, offline fixture with a fake embedder (n=12): at K=10 on graph-intent questions, fused recall
  is 0.875 against 0.594 for graph only.
- Live capture of 10 answers on the dev fixture API: 6 answered, 4 abstained, 0 errors. The single human
  rater gave usefulness a mean of 3.1 and clarity 2.3 on a 1-5 scale.
- Replayed 2026-11-29: `RagGroundingSuite` 16/16, including "a fabricated evidence ID makes the claim
  UNSUPPORTED and keeps it out of the answer".

## 13. Microservice architecture and API

One Scala 3 services image runs as two ECS Fargate services, `api` (1 task) and `worker` (0 tasks: no
consumer exists), behind an internet-facing ALB on HTTP port 80. The API is versioned (`/v1`), with
API-key authentication (SHA-256 digests from Secrets Manager), scopes, a per-principal rate limit of 2
req/s with burst 10, idempotency keys, sync and async jobs, a typed error model, and health and readiness
routes ([api-reference.md](../docs/api-reference.md)). Query and idempotency records are in memory per
task.

Final smoke test (the human's run, 2026-11-29): 9 of 9 checks PASS, including 401, 409, and 400 refusals
and the deployed revision check (commit `0c82710`, digest `sha256:12049aab...94a2`)
([smoke record](deployments/phase-17/smoke-record-dev.md); [addendum 01](releases/phase-17-final/manifest-addendum-01-smoke.md)).
Explain returned 403 by design (section 21). The specification's baseline asks for at least three
independently deployable services. This is two services from one image, and that gap is not resolved.

## 14. Terraform architecture

`infra/terraform` has a bootstrap root (state bucket, `prevent_destroy`) and an `envs/dev` root that
composes eleven modules: budget, data_lake, dynamodb, iam, kms, neptune, network, observability,
runtime, vectors, and workflow. Recorded decisions include us-east-1 only (D2), On-Demand EMR m5.xlarge
(D6), Neptune Serverless 1.0-2.5 NCU behind a toggle (D7), the runtime behind a toggle (D8), private
subnets with no NAT by default (D10), and embedding dimension 1024 (D13)
([service-limits.md](../docs/service-limits.md)). Final state: `scripts/plan.sh dev` at `1a16559` showed
"No changes" (plan sha256 `abca61af...ee86`); checkov 3.4.11 reported 594 passed, 0 failed, 48 skipped
([step 2 report](../docs/agent-runs/phase-17/step2-final-infra-infra-engineer.md),
[checkov-phase17.txt](../docs/agent-runs/phase-17/checkov-phase17.txt)). Every apply was run by the
human outside Claude Code.

## 15. Build, deployment, experiment, and reproduction automation

The sbt multi-project build has a single version ledger (`project/Versions.scala`) and the alias
`sbt check` as the definition of done (format check, compile, tests, marker). Source-controlled scripts
under `scripts/` cover check, package, plan, deploy, smoke-test, run-bounded-pipeline, run-experiment,
archive-evidence, rollback, and cleanup. Each is mapped to its permitted runners (docs/agents.md section
7). There is no CI workflow.

Replays on 2026-11-29:

- `sbt check`: exit 0, 793 tests, 0 failed, 2 skipped.
- `scripts/check.sh --skip-sbt`: every non-sbt step OK, `RESULT status=INCOMPLETE`, exit 3, the expected
  status when a step is skipped.
- Phase 15 plots regenerate byte for byte (`make-plots.sh --check`), and so do the 21 derived evaluation
  tables (`derive.py --check`).
- `sbt -batch clean check` from a clean clone at `ca15304` (the human's run, Phase 17 final gate):
  `[success]` in 492 s, 793 tests, 791 passed, 2 skipped, 0 failed, 0 errors
  ([clean-checkout-check.md](../docs/agent-runs/phase-17/clean-checkout-check.md)).
- Sources: [README replay record](../README.md#replay-record); [evaluation.md section 7](../docs/evaluation.md#7-reproducibility).

Release identity (commit, image digest, plan checksum, datasets, run IDs, versions, and jar checksums):
[release manifest](releases/phase-17-final/manifest.md).

## 16. Security and threat model

[docs/threat-model.md](../docs/threat-model.md) covers prompt injection, data poisoning, credential
exposure, over-permission, denial of service, destructive commands, and provenance tampering. Each
control there cites the file that implements it.

Observed security events:

- The read-only boundary held when tested. A stray bucket from the 2026-11-09 IAM test had been created
  by the admin role, and CloudTrail showed all four CreateBucket attempts by the read-only role
  AccessDenied ([Phase 17 human gate](../docs/agent-runs/phase-17/human-gate.md)).
- A Phase 00-09 repair found the read-only profile signing in with the admin role. The human repaired the
  permission set ([factory.md 2.7](../docs/evaluation/factory.md#27-manual-interventions-as-listed-in-the-gates)).
- Phase 03 review found that an auto-allowed dataset script could overwrite a hook file (CRITICAL). The
  allow rules were removed.

Accepted risks: the public HTTP listener with no WAF, accepted for short fixture sessions (Phase 14
gate), and guard residual risks RR-01 to RR-15.

## 17. Elasticity experiments

EMR managed scaling, core nodes 2 to 3, burst profile (24 reducers, 600 s cooldown).

| Run | Data | Scale-out | Scale-in | Evidence |
|---|---|---|---|---|
| B attempt 1 | synthetic sample-v1 | running 3 at 21:23:56Z | running 2 at 21:31:19Z | [B record](deployments/phase-15/B-hadoop-burst-attempt1.record), [plot](../experiments/phase-15/plots/b-timeline-sample-attempt1.svg) |
| B-real attempt 1 | real | observed | not observed: job 5 failed (AM exit 154) | [plot](../experiments/phase-15/plots/b-timeline-real-attempt1-failed.svg) |
| B-real attempt 2 | real | running 3 at 08:14:18Z; ContainerPending up to 378 | running 2 at 08:32:21Z; ContainerPending 0 | [B-real attempt 2 evidence](deployments/phase-15/B-hadoop-burst-real-attempt2.record), [plot](../experiments/phase-15/plots/b-timeline-real-attempt2.svg) |

Scaling delay bounds: scale-out [160, 536] s (sample) and [138, 558] s (real); scale-in after the end of
work [118, 217] s and [193, 327] s ([g5-scaling-delay.tsv](../experiments/phase-16/eval/derived/g5-scaling-delay.tsv)).

Query load D (fixture API, one api task, one key): 2xx throughput held at 2.0 req/s at 1, 3, 5, and 10
clients; 429 share 66 % to 96 %; 0 5xx; 2xx p99 113 to 509 ms
([g5-d-query-load.tsv](../experiments/phase-16/eval/derived/g5-d-query-load.tsv)).

Recovery F4 (API task stopped): 38.0 s of client downtime, then RECOVERED_STABLE. Idempotency F3 and
F3b: 9 of 9 checks match in each run. F3b showed that the key store does not survive a task replacement
([results-summary](../experiments/phase-15/results-summary.md#f3-f4-f3b-fixture-api-human-run-sealed)).

Interpretation: elasticity was shown for EMR only. D measures the rate limiter and the fixture path,
not service capacity, and ECS service scaling was never exercised (one task).

## 18. Retrieval and answer evaluation

Summarized in section 12; full tables, confidence intervals, and threats in
[evaluation.md sections 3-4](../docs/evaluation.md#3-retrieval). Main caveats:

- Retrieval used a 12-question fixture with a fake hashed bag-of-words embedder. "Fused" is graph-first
  concatenation, not score fusion.
- The answer benchmark was written alongside the pipeline in Phase 09. It was later spot-checked
  (B01-B13) by code-reviewer.
- The human rubric has one rater.
- No LLM answer was evaluated, because none was produced.

## 19. Agentic factory evaluation

Measured, regex-approximate ([evaluation.md section 6](../docs/evaluation.md#6-agentic-software-factory)):
first-pass acceptance 14 of 28 review cycles; 23 repair iterations; 12 BLOCKED-ON lines; 24 manual
intervention lines; 0 substantial human rewrites. The phase 00-14 study
([factory.md](../docs/evaluation/factory.md)) adds detail:

- factory-engineer passed first time in 0 of 7 units and produced all 6 recorded CRITICAL findings;
  build-engineer passed in 3 of 3.
- Phase 04 took 11 review rounds; later phases took 3 to 5. Part of that drop is the fast track (phases
  05-09: one review and one repair, the rest logged as 80 MINOR open risks).
- Most recorded guard blocks were false positives on harmless commands.

Interpretation: independent checks (test-engineer red tests, factory-engineer's own probe after a
reviewer APPROVE) caught defects that a single review missed, so one verdict was not enough for
safety-critical guard code. The guard's demonstrated value is fail-closed behavior, and its cost is real
friction: in this pass, R3-DEADLINE blocked one of documentation-engineer's own multi-segment `sed`
commands.

## 20. Cost analysis

All figures are **estimates** from unit prices (about USD 0.24 per m5.xlarge node-hour including the EMR
uplift; NAT about USD 0.05/h). None was checked against billing or Cost Explorer.

| Item | Estimate (USD) | Source |
|---|---|---|
| Phase 15 EMR runs (A 1-5, F1, B, A-real Hadoop, Part A, Part B 1-2, F1 rerun, B-real 1-2) | 2.60 | [g5-costs.tsv](../experiments/phase-16/eval/derived/g5-costs.tsv) |
| NAT window 1 (about 26.4 h, 2026-11-26 to 27) | 1.30 | same |
| Phase 16 Part B rerun (24 normalized instance hours) | 0.12 | same; [P16 step 2](../docs/agent-runs/phase-16/step2-part-b-real-pairs-deploy-engineer.md) |
| **Itemized total** | **4.02** | g5-costs.tsv `TOTAL` (it already includes the Phase 16 rerun) |
| NAT window 2: plan-8 apply (after 2026-11-27T21:39Z; exact NAT CreateTime not observed) to deletion at 2026-11-29T01:13:34Z | at most about 1.38 (at most 27.6 h at USD 0.05/h; computed for this report; NAT data processing not measured) | [results-summary status table](../experiments/phase-15/results-summary.md#status-table); [Phase 16 human gate](../docs/agent-runs/phase-16/human-gate.md) |
| D, F3, F3b, F4, G4 capture (fixture API requests) | cents, not measured | g5-costs.tsv; G4 cost bound USD 0.05 |
| Not itemized by any evidence | unknown | ALB hours, 4 interface endpoints across 2 AZs, the Fargate api task (running since Phase 14), Container Insights (on from plan 8 to the NAT-off plan), S3 storage (about 2.4 GB), CloudWatch logs, KMS key, secret, ECR storage |

Context: the human approved bounds of USD 8 for Phase 15 and USD 12 for the extension, within a
USD 25 budget ([phase-15 human gate](../docs/agent-runs/phase-15/human-gate.md)). The orchestrator's
running figure for the extension was about USD 4.0, against an itemized 2.7. The difference of about 1.3
is not itemized by any evidence (results-summary limitation 10). The ALB, endpoints, and api task kept
costing money until the cleanup of 2026-12-15 ([step 2 report](../docs/agent-runs/phase-17/step2-final-infra-infra-engineer.md));
the [after-cleanup inventory](../docs/agent-runs/phase-17/inventory-after-cleanup-dev.txt) shows them
gone (sections 2 and 3).

## 21. Failures and incident analysis

Every failed or negative run is kept with its record.

| Failure | Cause (from the record) | Response |
|---|---|---|
| Phase 15 A hadoop attempt 1 (two tries) | clean-tree gate refusal; then Step Functions role not authorized for `elasticmapreduce:AddTags` | IAM fix (plan 2) |
| A attempt 2 | service-linked role AWSServiceRoleForEMRCleanup missing | plan 3 created it |
| A attempt 3 | EMR service role lacked EC2 permissions (managed-policy request tag) | plan 4 |
| A attempt 4 | BOOTSTRAP_FAILURE; attributed to EMR security groups with no egress rules (the fix held in attempt 5) | plan 5 egress rule; about USD 0.26-0.32 lost |
| F1 Spark invalid config | failed safely, but from the wrong cause: Scala 2.12 runtime mismatch, before the config load | Scala 2.13 bootstrap (plan 8); the F1 rerun reached ConfigLoader but failed on the missing schema version, so rejection of the missing graph keys is still not observed |
| A-real Part B attempt 1 | "k-core peeling did not finish within 20 rounds"; the real graph needs 44 | repair 6, cap 200; attempt 2 COMPLETED; partial output left in S3 |
| B-real attempt 1 | job 5 AM exited 154 twice during a resize; cause attributed by timing only | rerun as attempt 2, which COMPLETED; the failure looks intermittent, but two runs give no rate |
| F3b attempt 1 | `SCHOLARCHAIN_SMOKE_API_KEY` not set; nothing sent | attempt 2 |
| Phase 15 plan 6 apply | partly failed (`InvalidRouteTableId.NotFound`), end state correct | create_before_destroy fix, applied with the next NAT toggle |
| Phase 16 step 2 dispatches 1-2 | jars and pairs uploaded to the curated bucket, which no runner can read, because the orchestrator's upload instructions named the wrong bucket; then the re-upload had not landed (HeadObject 404) | the human re-uploaded to the artifacts bucket; dispatch 3 COMPLETED; the misplaced copies stayed until the cleanup of 2026-12-15, which removed every S3 bucket ([after-cleanup inventory](../docs/agent-runs/phase-17/inventory-after-cleanup-dev.txt), section 9) |
| Phase 16 NAT-off apply | first attempt failed at the S3 backend (no credentials); the retry was refused as "Saved plan is stale"; the earlier belief that the first attempt changed nothing was wrong | re-plan showed "No changes"; CloudTrail shows the NAT deleted at 01:13:34Z; which attempt applied is not determined |
| Phase 17 explain endpoint | 403 FORBIDDEN with the smoke key | intended authorization: the route needs `query:read`, the key has `query:write` and `evidence:read`; a key with `query:read` is a human security decision |

Sources: [results-summary](../experiments/phase-15/results-summary.md#attempts-1-4-failed-no-job-ran-in-any-of-them),
[phase-15 human gate](../docs/agent-runs/phase-15/human-gate.md),
[phase-16 step 2](../docs/agent-runs/phase-16/step2-part-b-real-pairs-deploy-engineer.md),
[phase-16 step 3](../docs/agent-runs/phase-16/step3-nat-off-plan-infra-engineer.md),
[smoke record](deployments/phase-17/smoke-record-dev.md). No incident was opened under `docs/incidents/`.

## 22. Threats to validity

- **Small samples, one run per configuration.** n=48 gold pairs (one labeller), n=12 retrieval
  questions, n=10 ratings (one rater). No configuration was repeated, so there are no confidence
  intervals for performance.
- **Fixtures, not production paths.** Retrieval used a fake embedder. Answers came from a template
  synthesizer over synthetic fixtures. The two fixtures (`RuntimeFixtures`, `LocalFixture`) differ.
- **Bounded data.** 9520 DBLP records, one window, synthetic enrichment sources.
- **Measurement resolution.** 5-minute EMR CloudWatch buckets and 2-3 minute polls. Client latency came
  from a Windows host over the internet. Some node-level times are not in the committed raw files.
- **Records.** Run IDs were filled after the runs. Factory metrics are regex counts over condensed
  reports. Fast-track phases 05-09 have no review files. Most review files were assembled by the
  orchestrator.
- **Costs** are unit-price estimates.
- Full lists: [results-summary limitations 1-23](../experiments/phase-15/results-summary.md#limitations)
  and the threats in every section of [evaluation.md](../docs/evaluation.md).

## 23. Limitations

Against the specification's [minimum acceptance criteria](../docs/project-description.md#minimum-acceptance-criteria):

| # | Criterion | Status | Evidence |
|---|---|---|---|
| 1 | Real DBLP records processed | met (9520-record extract) | section 7 |
| 2 | Three additional real datasets linked | **not met**: the enrichment inputs were synthetic samples | section 3 |
| 3 | Hadoop does the initial distributed processing | met on EMR | section 7 |
| 4 | Spark consumes Hadoop output and runs graph analytics | met on EMR (Scala 2.13 bootstrap) | section 9 |
| 5 | Graph loaded into Neptune | **not met**: no cluster, no load, `UnavailableGraphStore` | inventory section 4 |
| 6 | Operational state in DynamoDB | **not met in practice**: tables exist, item-count estimate 0; runtime state in memory | inventory section 5 |
| 7 | Embeddings stored and queried in S3 Vectors | **not met**: indexes exist, no vectors | section 11 |
| 8 | Services run a graph plus vector RAG workflow | **not met** in deployment: fixture mode, `semantic = None` | section 12 |
| 9 | The LLM returns evidence-backed claims | **not met**: template synthesizer, no model call | section 12 |
| 10 | Terraform defines the deployed environment | met ("No changes" plan) | section 14 |
| 11 | Automation reproduces validation to cleanup | scripts exist; cleanup rehearsed in list mode, then run by the human on 2026-12-15 outside Claude Code ([after-cleanup inventory](../docs/agent-runs/phase-17/inventory-after-cleanup-dev.txt)); no CI | section 15 |
| 12 | Elastic behavior instrumented and demonstrated | met for EMR; not for ECS | section 17 |
| 13 | The agentic workflow generates and validates the deliverables | met, with disclosed manual actions | section 6 |
| 14 | The student can build and explain the project | for the human to demonstrate | [demo script](../docs/demo-script.md) |

The cause of 5 to 9 is one decision: the human chose Option A (fixture runtime) on 2026-11-25. After the
extension, the human decided not to build aws mode in Phase 15, because the application code it needs
does not exist: the release loader, the Neptune client and live graph store, the SQS adapter, the worker
and load-release subcommands, the Bedrock embedder and synthesis client, S3 Vectors retrieval in aws
mode, and a JSON-lines copy of the Part B export
([ext-plan8-infra-engineer.md](../docs/agent-runs/phase-15/ext-plan8-infra-engineer.md), "PART 0
inventory").

Further limitations:

- two ECS services from one image (baseline asks for three);
- the embedding model (`amazon.nova-2-multimodal-embeddings-v1:0`, aligned between Terraform and rag
  code in commit `4d50bb1`; before that the rag code named titan) was never exercised, and its 1024
  dimension rests on the phase-12 record;
- C, live E, F5, B0, F0, and F2 NOT RUN;
- no betweenness or participation coefficient;
- one time window;
- runtime topic, venue, and institution filters unsupported;
- 1 dangling accepted mention link in 30207;
- in-memory idempotency that does not survive a task replacement;
- the k-core cap of 200 is a heuristic;
- partial outputs of failed attempts stayed in S3 until the cleanup of 2026-12-15;
- public HTTP listener without WAF;
- OpenSearch not implemented;
- the two MINOR findings of [Phase 16 review 1](../docs/agent-runs/phase-16/review-01.md) stay open;
- the explain content and its `promptVersions` were not observed live;
- no evidence archive was made before the cleanup of 2026-12-15, and the account has 0 S3 buckets
  afterwards, so only the evidence committed to this repository remains
  ([after-cleanup inventory](../docs/agent-runs/phase-17/inventory-after-cleanup-dev.txt), section 9).

## 24. Lessons learned

Drawn from the records; each lesson names its evidence.

1. **Check cloud prerequisites before the first run.** Four EMR attempts failed before any job ran, each
   on a different missing permission, role, tag, or egress rule. Each needed a new plan and a human apply
   (results-summary attempts 1-4; Phase 15 plans 2-5). A read-only preflight against the EMR prerequisites
   would have found them in one pass.
2. **Test the runtime, not just the build.** The Scala 3 jars compiled and passed every local test, then
   failed on EMR's Scala 2.12 Spark (F1). An intended failure test exposed an unintended incompatibility,
   which is a reason to keep failure tests in the plan.
3. **Bounds tuned on samples break on real data.** The k-core cap of 20 was ample for sample-v1 (6
   rounds) and failed on the real graph (44 rounds). The benchmark path pairs named sample researchers and
   were all endpoint-missing on real data. Both needed real-data reruns (repair 6; Phase 16 step 1).
4. **Instructions are a failure surface too.** The orchestrator's upload instructions named the wrong
   bucket (Phase 16 step 2), and a stale-plan refusal was first misread as "nothing changed" (step 3).
   Read-only verification after each human action caught both.
5. **Independent checks beat a single approval.** test-engineer's red tests (phases 04 and 11) and
   factory-engineer's own probe after a reviewer APPROVE found defects the review missed (factory.md
   section 3).
6. **Fail-closed guards cost friction.** Most recorded guard blocks were false positives, and
   R3-DEADLINE blocks long command lines (factory.md 2.6; this pass). Short commands and the Write tool
   avoid them.
7. **Integration is the critical path.** Every adapter had passing contract tests, but no entrypoint
   connected the Spark export to the stores and the runtime. That missing glue, not any single
   component, is why criteria 5-9 are unmet (Phase 15 PART 0 inventory). It should have been built and
   exercised on a toy release long before Phase 15.
8. **Separating authorization scopes works as designed, and the smoke key shows its cost.** Explain
   could not be checked live because the smoke key was provisioned without `query:read`
   ([smoke record](deployments/phase-17/smoke-record-dev.md)).

## 25. Reproduction and cleanup instructions

- Build, test, and validate locally: [README, "Build, format, test, and package"](../README.md#build-format-test-and-package-local-no-aws).
- Bounded pipeline, plan, deploy, smoke, and API examples: README sections of those names and
  [docs/runbook.md](../docs/runbook.md).
- Replaying the agentic workflow (starting Claude Code, validating the factory, invoking each agent,
  replaying Phase 10, the gates, and comparing with the archive): [README, "Reproducing the agentic workflow"](../README.md#reproducing-the-agentic-workflow).
- Experiments and evaluation: [README, "Experiment reproduction"](../README.md#experiment-reproduction);
  [evaluation.md section 8](../docs/evaluation.md#8-reproduction).
- Demonstration: [docs/demo-script.md](../docs/demo-script.md).
- Cleanup: human only. Run `bash scripts/cleanup.sh dev` (list mode, rehearsed:
  [cleanup-dryrun-dev.log](../docs/agent-runs/phase-17/cleanup-dryrun-dev.log)), archive the grading
  evidence, apply once with `data_cleanup_mode = true`, then `terraform destroy`. Inventory before
  cleanup: [inventory-before-cleanup-dev.txt](../docs/agent-runs/phase-17/inventory-before-cleanup-dev.txt).
  Grading finished, and the human ran the real cleanup on 2026-12-15, outside Claude Code: apply with
  `data_cleanup_mode = true`, `cleanup.sh dev --execute`, `terraform destroy`, then manual deletion of
  the Terraform state bucket. No evidence archive was made first. Inventory after cleanup:
  [inventory-after-cleanup-dev.txt](../docs/agent-runs/phase-17/inventory-after-cleanup-dev.txt)
  (2026-12-15): no project resource still running or billed in any of 17 enabled regions. What remains
  (the KMS key pending deletion until 2026-12-22, the secret scheduled for deletion on or after
  2026-12-22, an empty Container Insights log group, non-billed history records, and items outside
  project Terraform) and the correction that the state bucket was deleted, not retained, are in
  [runbook section 6](../docs/runbook.md#6-cleanup).
