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
