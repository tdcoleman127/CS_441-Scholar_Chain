# Phase 07: agent report

This file collects the final report of every implementing agent in phase 07, verbatim, so that every phase folder has one `agent-report.md`. Reports are ordered by the time each was delivered (from its recovery header) or, where that is not recorded, by the commit that added the file; reports added in the same commit are listed by file name. Assembled on 2026-11-30 by the orchestrator from the report files already in this folder; no report text was changed. The individual files stay in this folder. Code-reviewer verdicts are in the `code-reviewer-report-*` files, and the human decision is in `human-gate.md`.

## Contents

1. [storage-engineer-report-wo07-blocked.md](storage-engineer-report-wo07-blocked.md), 2026-11-02T21:53:31Z (delivered)
2. [storage-engineer-report-wo07.md](storage-engineer-report-wo07.md), 2026-11-02T22:28:58Z (delivered)
3. [storage-engineer-repair1-report-wo07.md](storage-engineer-repair1-report-wo07.md), 2026-11-03T05:39:47Z (delivered)

Reviews in this folder: [code-reviewer-report-wo07-round1.md](code-reviewer-report-wo07-round1.md), [code-reviewer-report-wo07-round2.md](code-reviewer-report-wo07-round2.md)

Other files in this folder: `commit.txt`, `human-gate.md`, `prompt.md`


---

## 1. storage-engineer-report-wo07-blocked.md

> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `3abf831a-72c1-4a4a-a7b9-00a178c8334c`, subagent transcript `agent-a2db0e93cd5bcc6f5`, report delivered 2026-11-02T21:53:31Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: BLOCKED-ON
OWNER: storage-engineer
WORK ORDER: Phase 07 fast track, WO-07 (docs/agent-runs/fast-track-phases-05-09.md), Session B, parallel worktree.

Summary: I wrote nothing. The ownership hook blocks every Write and Edit in this worktree, including writes under modules/storage/**. I did not route around it with Bash writes, because that would bypass a guard. The worktree is clean.

FILES CREATED: none. Both Write attempts were blocked.
FILES MODIFIED: none.

COMMANDS RUN:
- git log, git branch, find, and cat on build.sbt, project/Versions.scala and the modules/core sources. All succeeded.
- find in the Coursier cache, then javap on the AWS SDK 2.57.8 jars (s3vectors, s3, dynamodb, aws-core). All succeeded.
- Write of modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/StorageError.scala and Retrier.scala. Both BLOCKED by guard-ownership with: "no agent owns '.claude/worktrees/agent-a2db0e93cd5bcc6f5/modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/storageerror.scala' in the docs/agents.md ownership map. Stop and return STATUS: BLOCKED-ON with BLOCKED-ON OWNER: factory-engineer".
- Grep of .claude/hooks/common.sh and guard-ownership.sh in the main tree, to find the cause.
- git status --short: empty (clean). git branch --show-current: worktree-agent-a2db0e93cd5bcc6f5.

TEST RESULTS: none. Nothing was implemented.
VALIDATION RESULTS: sbt check was not run (no changes).

ASSUMPTIONS: The block comes from where the worktree sits, not from the target paths. The same paths in the main tree map to storage-engineer.

RISKS:
- Phase 07 cannot run in a `.claude/worktrees/*` worktree until this is fixed. Any other parallel session in such a worktree will hit the same block.
- Bypassing the guard with Bash heredocs would be technically possible, because guard-ownership fences only the Write and Edit tools. It would defeat the ownership control, so I did not do it, and nobody else should.

MANUAL ACTION REQUIRED: The human picks one of these:
- (a) Rerun WO-07 in the main tree after Phase 06a finishes. This is the simplest option and needs no amendment.
- (b) Create the worktree outside the repository's `.claude/` directory. The hook would still resolve paths against CLAUDE_PROJECT_DIR, so check this first.
- (c) Have factory-engineer propose a ratified change so `sc_repo_root` / `guard-ownership.sh` resolve paths relative to the active worktree root. This needs human ratification and a restart.

BLOCKED-ON OWNER: factory-engineer (hook path resolution and ownership map; human ratification required). Option (a) avoids the amendment.

BLOCKED-ON EVIDENCE:
- Blocked path: `.claude/worktrees/agent-a2db0e93cd5bcc6f5/modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/StorageError.scala`; Retrier.scala was blocked the same way.
- Cause: `.claude/hooks/common.sh:52-55` (`sc_repo_root`) returns `CLAUDE_PROJECT_DIR`, the main tree `C:/Users/figge/OneDrive/Desktop/UIC Folder/CS 441/CS_441-Scholar_Chain`. Paths are therefore taken relative to the main tree, so worktree files become `.claude/worktrees/...`. `.claude/hooks/guard-ownership.sh:45` maps `.claude/*` to `none`.
- Worktree: `C:/Users/figge/OneDrive/Desktop/UIC Folder/CS 441/CS_441-Scholar_Chain/.claude/worktrees/agent-a2db0e93cd5bcc6f5`, branch `worktree-agent-a2db0e93cd5bcc6f5`, clean, no commits.

NEXT GATE: Human picks (a), (b) or (c). Then storage-engineer reruns WO-07 in a fresh context, then sbt check, then code-reviewer.

STORE KEYS AND IDEMPOTENCY RULES (planned, not built; for the rerun):
- S3:
  - Prefixes: raw/, curated/, graph/, semantic-context/, reports/, logs/.
  - Versioned keys: `<prefix>/<artifact>/v<schema>/run=<runId>/<name>`.
  - Each object carries a `sc-content-hash` metadata value: sha256 over the exact bytes.
  - Writes use PutObject with `ifNoneMatch("*")`. On a 412, the adapter compares hashes: equal means AlreadyPresent, different means ConditionalConflict.
  - Run manifest key: `<runManifestPrefix>/<runId>/run-manifest.json`.
- DynamoDB:
  - Tables are named `<dynamodb-table-prefix>-<logical>`, with generic `pk`/`sk` attributes:

    | Table | pk | sk |
    |---|---|---|
    | RunLedger | `RUN#<runId>` | `MANIFEST`, `STEP#<step>`, or `REJECT#<scope>#<key>` |
    | EntityLinkCache | `MENTION#<mentionId>` | `POLICY#<policyVersion>` |
    | QuerySession | `SESSION#<id>` | `TURN#<6-digit turn>`, plus a `ttl` attribute |
    | EvidenceBundle | `BUNDLE#<bundleId>` | `V1` |
    | ArtifactRegistry | `ARTIFACT#<type>#<name>` | `RUN#<runId>` |

  - Creates are PutItem with `attribute_not_exists(pk)` and `ReturnValuesOnConditionCheckFailure.ALL_OLD`. The adapter compares the `contentHash` attribute to tell an identical replay from a conflict.
  - Status transitions use a `version` attribute for optimistic locking.
  - Every item carries `sourceDataset`, `sourceRecordId` and `pipelineRunId`.
- S3 Vectors:
  - The vector key is the core `chunk:v1:<hex>` ID.
  - Filterable metadata: entityId, docType, windowStart, windowEnd, sourceDataset, sourceRecordId, pipelineRunId, modelVersion, textHash.
  - Non-filterable: textRef, an S3 key under semantic-context/.
  - Unknown or long-text keys are rejected.
  - Identical duplicates in a batch are collapsed. Conflicting duplicates are rejected and recorded as RunLedger REJECT items.
  - PutVectors is an upsert, so replays are idempotent.
- Neptune:
  - The bulk loader reads openCypher CSV files from `graph/neptune-bulk-load/v1/run=<runId>/csv/`. The manifest and evidence JSON sit outside that prefix.
  - Node IDs are the stable IDs. AUTHORED edges get a `gedge:v1` ID. COAUTHORED_WITH edges use the `coedge:v1` edgeId and carry jointPublicationCount, firstYear, lastYear, windowStart, windowEnd, policyVersion, confidence, evidencePointer and provenance.

QUERY BOUNDS (planned):
- Direct-coauthor result limit: 1 to 100.
- Path depth: 1 to 4, chosen from fixed constant templates, because openCypher cannot parameterize a variable-length bound.
- Path result limit: 1 to 20.
- Timeout: 5 s by default, capped at 10 s.
- All values go in as `$params`; no string concatenation.

RETRY AND TIMEOUT POLICY (planned):
- At most 4 attempts, exponential backoff with full jitter, 100 ms base, 2 s cap.
- Only idempotent operations are retried, and only on throttling, timeout or 5xx errors.
- SDK clients would be built with `AwsRetryStrategy.doNotRetry()` (confirmed in aws-core 2.57.8) so retries don't stack.

LOAD TEST RESULTS: none (not run).

REQUIRED IAM ACTIONS (for infra-engineer), provisional until the rerun:
- s3:PutObject, s3:GetObject, s3:ListBucket on the raw and curated buckets.
- dynamodb:PutItem, GetItem, Query, UpdateItem on the five `<prefix>-*` tables.
- s3vectors:PutVectors, GetVectors, QueryVectors on the five indexes.
- Neptune loader role: s3:GetObject and s3:ListBucket on the graph/ prefix.

Note: the aws-docs MCP server failed to connect this session, so service limits are unverified. The work order defers that check anyway.


---

## 2. storage-engineer-report-wo07.md

> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `3abf831a-72c1-4a4a-a7b9-00a178c8334c`, subagent transcript `agent-ac6adf192bc3eb12a`, report delivered 2026-11-02T22:28:58Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE
OWNER: storage-engineer
WORK ORDER: Phase 07 fast track (docs/agent-runs/fast-track-phases-05-09.md, WO-07). Rerun in the main tree. Built the essential storage layer: ports, S3, DynamoDB and S3 Vectors adapters, the Neptune bulk-load generator and openCypher templates, and in-memory fakes, with tests.

Result: the storage layer is built and `sbt check` passed with exit code 0. All 40 storage tests that ran passed; the 2 live-AWS tests were skipped by design, as ordered.

FILES CREATED (base C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\):
- main\scala\edu\uic\cs441\scholarchain\storage\StorageError.scala (typed errors, WriteOutcome, Idempotency.resolveExisting)
- main\scala\edu\uic\cs441\scholarchain\storage\Retry.scala (RetryPolicy, Retry.run, injectable Sleeper)
- main\scala\edu\uic\cs441\scholarchain\storage\AwsClients.scala (client override config, AwsErrors.classify)
- main\scala\edu\uic\cs441\scholarchain\storage\objectstore\ObjectStore.scala (ObjectStore port, S3Prefix, ObjectKey, RunManifestWriter)
- main\scala\edu\uic\cs441\scholarchain\storage\objectstore\S3ObjectStore.scala
- main\scala\edu\uic\cs441\scholarchain\storage\kv\KeyValueStore.scala (Table, TableItem, KeyValueStore port)
- main\scala\edu\uic\cs441\scholarchain\storage\kv\Tables.scala (Keys, RunLedgerTable, EntityLinkCacheTable, QuerySessionTable, EvidenceBundleTable, ArtifactRegistryTable; also RejectRecord, RunStep, SessionTurn, ArtifactRecord)
- main\scala\edu\uic\cs441\scholarchain\storage\kv\DynamoDbKeyValueStore.scala
- main\scala\edu\uic\cs441\scholarchain\storage\vectors\VectorStore.scala (VectorIndex, MetaValue, VectorMetadata, VectorStore port)
- main\scala\edu\uic\cs441\scholarchain\storage\vectors\VectorLoader.scala
- main\scala\edu\uic\cs441\scholarchain\storage\vectors\S3VectorsStore.scala
- main\scala\edu\uic\cs441\scholarchain\storage\graph\NeptuneBulkLoad.scala (NeptuneBulkLoad.plan, NeptuneBulkLoadWriter)
- main\scala\edu\uic\cs441\scholarchain\storage\graph\GraphQueries.scala (GraphStore port, CypherQuery, templates)
- main\scala\edu\uic\cs441\scholarchain\storage\fakes\InMemoryStores.scala (InMemoryObjectStore, InMemoryKeyValueStore, InMemoryVectorStore, InMemoryGraphStore; all support failure injection through failNext)
- test\scala\edu\uic\cs441\scholarchain\storage\Fixtures.scala
- test\scala\edu\uic\cs441\scholarchain\storage\RetryAndObjectStoreSuite.scala (10 tests)
- test\scala\edu\uic\cs441\scholarchain\storage\KeyValueTablesSuite.scala (11)
- test\scala\edu\uic\cs441\scholarchain\storage\VectorLoaderSuite.scala (9)
- test\scala\edu\uic\cs441\scholarchain\storage\NeptuneGraphSuite.scala (10)
- test\scala\edu\uic\cs441\scholarchain\storage\AwsIntegrationSuite.scala (2, gated, not run)

FILES MODIFIED: none. Nothing outside modules/storage/** was touched; the untracked spark files were left alone. The .gitkeep placeholders are unchanged.

COMMANDS RUN:
- javap against the 2.57.8 SDK jars in the Coursier cache, to verify the API facts. Confirmed: PutObjectRequest.ifNoneMatch and metadata; PutItemRequest.returnValuesOnConditionCheckFailure; ConditionalCheckFailedException.hasItem and item; AwsRetryStrategy.doNotRetry; ClientOverrideConfiguration retryStrategy, apiCallTimeout and apiCallAttemptTimeout; ApiCallTimeoutException and ApiCallAttemptTimeoutException; PutInputVector key, data and metadata(Document); VectorData.float32; QueryVectorsRequest topK, filter, returnMetadata and returnDistance; QueryOutputVector key, distance and metadata; Document.fromMap, fromString and fromNumber.
- `sbt storage/compile`: [success], no warnings.
- `sbt storage/test`: "Passed: Total 42, Failed 0, Errors 0, Passed 40, Skipped 2".
- `sbt fmt`: reformatted 17 storage sources.
- `sbt check`: exit=0.
- Two earlier attempts were blocked by guard-dangerous. Both times my grep filter contained a word the guard blocks ("set", then "markTestRun"); the sbt commands themselves were fine. I rewrote the filters and did not work around the hook.

TEST RESULTS (exact `sbt check` lines observed):
- [info] Passed: Total 19, Failed 0, Errors 0, Passed 19
- [info] Passed: Total 42, Failed 0, Errors 0, Passed 40, Skipped 2   (storage)
- [info] Passed: Total 145, Failed 0, Errors 0, Passed 145
- [info] Passed: Total 66, Failed 0, Errors 0, Passed 66
- [info] Passed: Total 2, Failed 0, Errors 0, Passed 2
- [info] Passed: Total 35, Failed 0, Errors 0, Passed 35
- [info] markTestRun: updated ...\.claude\.last-test-run
- [success] Total time: 77 s (0:01:17.0), completed Nov 2, 2026, 4:27:37 PM

The storage line is the only one I can attribute to a module with certainty. The 2 skipped tests are the gated live-AWS tests.

VALIDATION RESULTS:
- Boundary check: storage imports only core, the AWS SDK (s3, dynamodb, s3vectors, core, auth, regions), upickle/ujson, and the JDK and Scala standard libraries. A grep for hadoop, spark, rag, services and org.apache found nothing ("no forbidden imports").
- No secrets. No AWS calls were made. No resource lifecycle calls (create, delete or configure) exist anywhere in storage.

STORE KEYS AND IDEMPOTENCY RULES:
- S3:
  - Prefixes: raw/, curated/, graph/, semantic-context/, reports/, logs/.
  - Versioned key: `<prefix>/<artifact>/v<schema>/run=<runId>/<name>`. Every segment must match `[A-Za-z0-9][A-Za-z0-9._=:-]{0,199}` and must not contain `..`. runId must be a valid `run:v1` ID.
  - Run manifest key: `<storage.run-manifest-prefix>/<runId>/run-manifest.json`. The manifest is core RunManifest via Wire, and the writer checks that runId matches StableIds.runId before writing.
  - Every object carries the user metadata `sc-content-hash` = `sha256:<hex of bytes>`.
  - PutObject uses `If-None-Match: *`. On a 412 or 409 the adapter runs HeadObject and compares hashes: equal means AlreadyPresent, different means ConditionalConflict. There is no overwrite or delete path.
- DynamoDB:
  - Tables are named `<dynamodb-table-prefix>-<logical>`, with string attributes `pk` (HASH) and `sk` (RANGE):

    | Table | pk | sk |
    |---|---|---|
    | run-ledger | `RUN#<runId>` | `MANIFEST`, `STEP#<step>`, or `REJECT#<scope>#<key or sha256 of key>` |
    | entity-link-cache | `MENTION#<mentionId>` | `POLICY#<policyVersion>` |
    | query-session | `SESSION#<id>` | `TURN#<6 digits>`, plus `ttl` |
    | evidence-bundle | `BUNDLE#<bundleId>` | `V1` |
    | artifact-registry | `ARTIFACT#<type>#<name>` | `RUN#<runId>` |

  - Item attributes: pk, sk, payload (canonical JSON), contentHash (sha256 of payload), sourceDataset, sourceRecordId, pipelineRunId, version (N), status (optional), ttl (N, optional).
  - Creates use `attribute_not_exists(pk)` with ReturnValuesOnConditionCheckFailure=ALL_OLD, then compare contentHash: equal means AlreadyPresent, different means ConditionalConflict.
  - Status transitions put with `#v = :expected` on `version`; the new version must be expected + 1. A failed check returns VersionConflict, and transitions are never retried.
  - MatchDecision and EvidenceBundle are validated by core before any write. Key components containing `#` are rejected. A reject key that is not safe is replaced by its sha256.
- S3 Vectors:
  - The vector key is the core `chunk:v1:<hex>` ID.
  - Filterable metadata: entityId, docType, windowStart, windowEnd (integers, optional as a pair), sourceDataset, sourceRecordId, pipelineRunId, modelVersion, textHash.
  - Non-filterable metadata: textRef, which must be an S3 key under semantic-context/.
  - Rejected: unknown keys, missing required keys, wrong value types, strings over 256 characters, filterable metadata over 2048 bytes, an unknown docType or dataset, a malformed run ID or hash, a wrong dimension, non-finite values, and a non-chunk key.
  - Duplicates in one load: identical copies collapse; conflicting copies are all rejected.
  - Every reject is recorded as a RunLedger item `REJECT#vector:<index>#<key>` that keeps the record's provenance.
  - PutVectors is an upsert, so replaying a load gives the same index state (tested).
- Neptune:
  - openCypher CSV goes under `graph/neptune-bulk-load/v1/run=<runId>/csv/` in four files: nodes-researcher, nodes-work, rel-authored, rel-coauthored-with.
  - Outside that prefix: `evidence/coauthored-with.jsonl` (edgeId, supportingWorkIds, provenance) and `load-manifest.json`, which is written last.
  - AUTHORED edges use the `gedge:v1` graphEdgeId with window None. COAUTHORED_WITH edges use the core `coedge:v1` edgeId and carry jointPublicationCount, firstYear, lastYear, windowStart, windowEnd, policyVersion, confidence, evidencePointer (`<evidence key>#<edgeId>`), and the three provenance fields.
  - Rows are sorted by ID and the output is byte-identical for the same input, so replays come back AlreadyPresent (tested).
  - Rejected: records that fail the core validator, conflicting duplicate IDs, and edges whose endpoints are not nodes in this load.

QUERY BOUNDS:
- Direct coauthors: limit 1 to 100. Paths: depth 1 to 4 and limit 1 to 20, and the endpoints must differ.
- Timeout: 5000 ms by default, at most 10000 ms.
- Windows must have start <= end. Researcher IDs are validated against the core format.
- The templates are constant strings. Each path depth has its own precomputed template, because openCypher cannot take a variable-length bound as a parameter. Every value is passed as `$researcherId`, `$fromId`, `$toId`, `$windowStart`, `$windowEnd` or `$limit`.
- Vector query: topK 1 to 30, equality filters on filterable keys only.
- Table query: limit 1 to 100.

RETRY AND TIMEOUT POLICY:
- RetryPolicy.Default: at most 4 attempts, full-jitter exponential backoff, 100 ms base, 2000 ms cap.
- Only Throttled, Timeout and Unavailable (5xx or transport) errors are retried.
- What is retried: create-if-absent writes (a retry after a lost response resolves by content hash), vector upserts, and reads.
- Never retried: status transitions (updateIfVersion), conflicts, and invalid input.
- SDK clients are built with AwsClients.overrideConfiguration(): AwsRetryStrategy.doNotRetry(), apiCallTimeout 10 s, apiCallAttemptTimeout 5 s.
- Vector batch size defaults to 100 (allowed 1 to 500); each batch runs under the retry policy. A batch that still fails stops the load and returns a typed error; the batches already written are safe to replay.

LOAD TEST RESULTS: The bounded load test ran in the test suite against fakes and fixtures only; no separate load harness exists.
- 250 vectors in batches of 100 made 3 PutVectors calls and stored 250 vectors.
- Reloading 5 vectors gave the same report and the same stored state.
- The Neptune plan replayed through the writer: 6 objects came back AlreadyPresent on the second write.
- No load was run against real Spark 06a output, which is uncommitted and not mine to touch.

ASSUMPTIONS:
- Physical vector index names are `<storage.vector-index>-<logical>`, for example `<prefix>-researcher-profile-v1`. infra must create indexes with these names, with textRef as non-filterable metadata.
- QuerySession, ArtifactRecord, RejectRecord and RunStep are storage-local records, because core has no equivalents.
- I used the openCypher CSV format (`:ID`, `:LABEL`, `:START_ID`, `:END_ID`, `:TYPE`, `name:Type`). I could not check the format against AWS docs because the aws-docs MCP server failed to connect this session (CONNECTION_CLOSED).
- The fakes live in main, not test, so rag and services tests can reuse them.

RISKS:
1. Unverified against current AWS docs (aws-docs failed to connect):
   - Whether Neptune openCypher accepts `LIMIT $limit` and `all(...)` list predicates.
   - Whether an empty Int field in the bulk-load CSV is accepted (Work.year and AUTHORED.year can be absent).
   - The S3 Vectors limits I assumed: 500 vectors per PutVectors call, topK of 30, 2 KB of filterable metadata.
   - The `$eq`/`$and` filter syntax.
2. Field-name gap: Spark 06a rows use firstCollaborationYear and lastCollaborationYear; core CoauthorEdge uses coauthoredWorkCount, firstYear and lastYear. The bulk load maps from core CoauthorEdge, writing jointPublicationCount from coauthoredWorkCount. Spark output needs a mapping into core CoauthorEdge, owned by spark-engineer or domain-engineer.
3. Core DocumentType has no topic or institution summary value, so topic-institution-summary-v1 vectors cannot yet carry a precise docType or chunk-ID document type. domain-engineer needs to add one.
4. There is no live Neptune query executor, by design (no neptunedata client). GraphStore has only the in-memory fake, and CypherQuery objects are ready for an executor.
5. Newlines in titles are flattened to spaces in the CSV, which loses data in that field only.
6. The DynamoDB and S3 adapters have no emulator contract test; only fakes plus the gated live suite cover them.
7. Not done (deferred): OpenSearch, ResearcherMetricCache, the other Neptune relationship types, and the live AWS integration run.

MANUAL ACTION REQUIRED:
- To run the live suite later, under the approved profile only, set SCHOLARCHAIN_STORAGE_IT_PROFILE, AWS_REGION, SCHOLARCHAIN_IT_CURATED_BUCKET and SCHOLARCHAIN_IT_TABLE_PREFIX. The suite only creates if absent: no deletes and no overwrites.
- Re-verify the service limits in RISKS 1 once aws-docs connects.

BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: none
NEXT GATE: code-reviewer review of modules/storage/** (contract tests and bounded load evidence above), then a human commit.

REQUIRED IAM ACTIONS (for infra-engineer):
- S3, on the curated and raw bucket ARNs: s3:PutObject, s3:GetObject. HeadObject is authorized by s3:GetObject. Grant no s3:DeleteObject.
- DynamoDB, on the 5 table ARNs: dynamodb:PutItem, dynamodb:GetItem, dynamodb:Query. Enable TTL on `ttl` for query-session. Key schema is pk (S) HASH and sk (S) RANGE.
- S3 Vectors, on the vector bucket and index ARNs: s3vectors:PutVectors, s3vectors:QueryVectors, s3vectors:GetVectors (needed when returnMetadata is true, per my understanding; verify). Grant no delete actions.
- Neptune bulk load (later, run by the loader role): s3:GetObject and s3:ListBucket on the graph/neptune-bulk-load/ prefix.


---

## 3. storage-engineer-repair1-report-wo07.md

> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `3abf831a-72c1-4a4a-a7b9-00a178c8334c`, subagent transcript `agent-a26d88b869cc8965a`, report delivered 2026-11-03T05:39:47Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE
OWNER: storage-engineer
WORK ORDER: Phase 07 repair-01 (fast track, WO-07). Repair code-reviewer MAJOR findings F1, F2 and F3. Also fixed the optional S3 404-after-409 item, because it was small.

Summary: all three findings are fixed, plus the S3 item. `sbt check` is green: storage now has 47 tests (45 passed, 2 skipped, up from 42). Each new test failed when I temporarily reverted its fix, and passed again after I restored it.

FILES CREATED: none

FILES MODIFIED (all in modules/storage, all untracked phase-07 files):
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\main\scala\edu\uic\cs441\scholarchain\storage\kv\Tables.scala
  - `Keys.reject` now takes a third argument, `digest`.
  - New `RejectRecord.digest` (the object is new).
  - New `RunStepPayload`.
  - `putStep` now writes `RunStepPayload`.
  - `recordReject` uses the digest in the sort key.
  - Key-schema scaladoc updated.
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\main\scala\edu\uic\cs441\scholarchain\storage\vectors\VectorLoader.scala
  - Removed `distinctBy(key)`. It now builds one RejectRecord per conflicting or invalid record, removes exact duplicates with `.distinct`, and sorts by (key, digest).
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\main\scala\edu\uic\cs441\scholarchain\storage\objectstore\S3ObjectStore.scala
  - A 404 from HeadObject after a 409 now becomes the retryable `Unavailable`.
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\test\scala\edu\uic\cs441\scholarchain\storage\NeptuneGraphSuite.scala
  - One new writer-level test.
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\test\scala\edu\uic\cs441\scholarchain\storage\VectorLoaderSuite.scala
  - One new test: provenances differ, and the replay runs in reverse order.
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\test\scala\edu\uic\cs441\scholarchain\storage\KeyValueTablesSuite.scala
  - Two new tests: the RunLedger rejects test and the putStep test.
  - Two tests adjusted: the Keys.reject test now checks the exact sort key, and the conditional-write conflict test now runs at store level (explained under ASSUMPTIONS).
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\test\scala\edu\uic\cs441\scholarchain\storage\RetryAndObjectStoreSuite.scala
  - One new test with a stub S3Client (StubS3).

NeptuneBulkLoad.scala is unchanged. Its writer works as-is now that reject keys are unique. modules/spark, modules/core and everything outside modules/storage are untouched. I checked with `find modules -name "*.scala" -mmin` after each sbt run, and only storage files appeared.

COMMANDS RUN:
1. `sbt -batch fmt "storage/test"` exited 0 with `[info] Passed: Total 47, Failed 0, Errors 0, Passed 45, Skipped 2`.
2. Negative control A: backed up the files to the scratchpad and reverted three fixes with sed (constant digest, `write(step)` payload, `afterConcurrentWrite = false`). `sbt -batch "storage/test"` exited 1 with `Failed: Total 47, Failed 5, Errors 0, Passed 40, Skipped 2`. Files restored afterwards.
3. Negative control B: changed `.distinct` back to `.distinctBy(_.key)` in VectorLoader, with the digest left in place.
   - The guard-dangerous hook blocked my first sed attempt as a false positive ("references secret material", probably because of the `.key` substring). I did not try to get around it. I backed up with `cp` and made the temporary change with the Edit tool.
   - `sbt -batch "storage/testOnly ...VectorLoaderSuite"` exited 1 with `Failed: Total 10, Failed 1, Errors 0, Passed 9`. File restored afterwards.
4. `sbt -batch fmt check` exited 0. I grepped its output in a separate command.

TEST RESULTS (exact `sbt check` lines):
```
[info] Passed: Total 19, Failed 0, Errors 0, Passed 19
[info] Passed: Total 145, Failed 0, Errors 0, Passed 145
[info] Passed: Total 47, Failed 0, Errors 0, Passed 45, Skipped 2
[info] Passed: Total 35, Failed 0, Errors 0, Passed 35
[info] Passed: Total 66, Failed 0, Errors 0, Passed 66
[info] Passed: Total 3, Failed 0, Errors 0, Passed 3
[info] markTestRun: updated C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\.claude\.last-test-run
[success] Total time: 116 s (0:01:56.0), completed Nov 2, 2026, 11:38:34 PM
```
The 47-test line is storage. The 2 skipped are the live-AWS integration tests, gated on the approved profile as before.

NEGATIVE CONTROLS OBSERVED (control A, all fixes reverted together):
- NeptuneGraphSuite, writer test, failed at :109 with "writer must not abort on its own rejects: Left(ConditionalConflict(...REJECT#graph:Researcher#researcher:sc1:772a...#0000000000000000 ...))". This is the duplicate-CanonicalResearcher case from F1.
- KeyValueTablesSuite, rejects test, failed at :119: "0000000000000000 is equal to 0000000000000000".
- KeyValueTablesSuite, putStep test, failed at :137: "Right(AlreadyPresent) is equal to Right(AlreadyPresent)". This is the F3 bug reproduced.
- VectorLoaderSuite, new test, failed at :91 with "Left(ConditionalConflict(...REJECT#vector:researcher-profile-v1#chunk:v1:f127...))" on the reverse-order replay. This is the F2 bug reproduced.
- RetryAndObjectStoreSuite, S3 test, failed at :133 with "Left(Failed(s3:HeadObject,404))".

Control B (distinctBy key with the digest kept) made the new vector test fail at :94, the assertion that both provenances r/7 and r/8 are recorded.

After restoring the fixes, all of these tests pass inside `sbt check`.

VALIDATION RESULTS:
- `sbt check` is green: format check, compile, tests and markTestRun.
- No bounded load test was run against fixtures in this repair. The repair was limited to the three findings, and the existing fixture-level replay tests cover it.

STORE KEYS AND IDEMPOTENCY RULES (the reject-key scheme I chose, shared by F1 and F2):
- RunLedger reject sort key: `REJECT#<scope>#<safeOrHash(key)>#<digest>`.
- `digest = RejectRecord.digest(r)`, which is the first 16 hex characters of `CanonicalHash.hashFields(Seq(scope, key, reason, sourceDataset.wire, sourceRecordId, pipelineRunId))`. hashFields is a length-prefixed, NFC-normalized SHA-256. runId is already in the partition key.
- What the scheme gives:
  - Rejects under the same entity ID with a different reason or provenance get their own items, each carrying its own provenance attributes.
  - The same reject maps to the same item and resolves as AlreadyPresent, whatever the input order.
  - Rejects that are exactly identical (same scope, key, reason and provenance) collapse into one item. Example: Neptune `ab` and `conflict`, which share an edge ID, provenance and reason.
- Changed contract: a second recordReject with a different reason under the same entity key is now Written as its own item instead of ConditionalConflict. That is the required behavior.
- STEP items (F3):
  - Payload is now `RunStepPayload(step, status)`, so status is part of the hashed content.
  - An identical replay gives AlreadyPresent. A different status gives ConditionalConflict and the stored item is never overwritten.
  - The `status` attribute is still stored at the top level.
  - KeyValueStore, DynamoDbKeyValueStore and InMemoryKeyValueStore are unchanged. Both adapters already decide on the payload hash, so they stay consistent with each other.

F3 OPTION CHOSEN: include status in the hashed content (option 1). It is the simplest change because it touches only RunLedgerTable. putStep stays create-only. Status changes across a step's life should be written as separate steps, or a versioned step transition should be added in a later work order.

QUERY BOUNDS: unchanged. `rejects(runId, limit)` is still bounded to 1..100, and it reads the RunLedger partition, which also holds MANIFEST and STEP items.

RETRY AND TIMEOUT POLICY:
- Unchanged, except that S3 PutObject 409 followed by a HeadObject 404 now returns `StorageError.Unavailable("s3:HeadObject", "object not yet committed after 409")`. That error is retryable, so the bounded retry re-attempts the idempotent create.
- A 404 after a 412 is still non-retryable `Failed`, and the test asserts that.
- No policy values changed.

LOAD TEST RESULTS: no separate bounded load run. The new writer test covers a full plan write: 6 objects, all rejects in the ledger, and a replay where every file and every reject returns AlreadyPresent with the ledger item count unchanged.

REQUIRED IAM ACTIONS (for infra-engineer): none new. s3:GetObject, which backs HeadObject, s3:PutObject and dynamodb:PutItem/GetItem/Query were already required.

ASSUMPTIONS:
- Rejects that are exactly identical in (scope, key, reason, provenance) are one logical reject and are stored once. The Neptune plan still lists 4 rejects for the reviewer's input, and the manifest `rejectCount` counts plan rejects. So the ledger item count can be lower than `rejectCount` when such identical rejects occur (3 vs 4 for the reviewer's input).
- I changed the existing KeyValueTablesSuite conditional-write test to use `store.putIfAbsent` directly with two TableItems under the same key. Its old reject-based setup now correctly produces two items. The conflict guarantee is still tested there and in the putStep test.

RISKS (new or changed):
- R1: The digest is a 64-bit prefix. A collision between two different rejects under the same scope and key would show up as ConditionalConflict, a typed error rather than silent loss. The probability is negligible.
- R2: `rejectCount` in the Neptune manifest can be higher than the number of distinct ledger reject items, as described under ASSUMPTIONS. If the reviewer wants exact parity, dedupe `plan.rejects` in the plan. That is a small follow-up.
- R3: The reject sort-key format changed (a `#<digest>` suffix was added). Phase 07 is unmerged and nothing has been loaded to a shared environment, so no data migration is needed. If anything was ever written with the old format, the old items would coexist with the new ones and would not be overwritten.
- R4: Changing a step's status is now an explicit conflict. There is no versioned step transition yet. A caller that wants running → failed must record a new step name or wait for a transition API.
- The S3 404-after-409 fix is tested only against a stub S3Client, not live S3.

MANUAL ACTION REQUIRED: none. The phase-07 files remain untracked, ready for the code-reviewer re-review and the human commit.
BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: none
NEXT GATE: code-reviewer re-review of the Phase 07 repair-01 diff (F1, F2, F3 and the S3 item), then the human decision and commit.
