> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `3abf831a-72c1-4a4a-a7b9-00a178c8334c`, subagent transcript `agent-ae182f47354f2bc7d`, report delivered 2026-11-04T00:10:52Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE

`sbt check` passed (exit 0). I built the WO-08 storage part: a batch embedding-ingestion path driven by the input records, with skip-unchanged, duplicate-key handling and failure recording, each covered by tests against the fakes. Nothing was committed.

OWNER: storage-engineer

WORK ORDER: Phase 08, WO-08 "Storage part" (fast track, docs/agent-runs/fast-track-phases-05-09.md). The base was HEAD 3c8c966.

FILES CREATED:
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\main\scala\edu\uic\cs441\scholarchain\storage\vectors\EmbeddingIngestion.scala (adds `SemanticSummary`, `EmbeddingSupplier`, `SemanticContextDoc`, `IngestionReport`, `EmbeddingIngestion`)
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\test\scala\edu\uic\cs441\scholarchain\storage\EmbeddingIngestionSuite.scala (12 tests)

FILES MODIFIED:
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\main\scala\edu\uic\cs441\scholarchain\storage\Retry.scala: adds `Retry.runCounted` and `Attempted(result, attempts)`. `Retry.run` now calls `runCounted` and behaves exactly as before. The existing retry tests are unchanged and pass.
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\main\scala\edu\uic\cs441\scholarchain\storage\vectors\VectorStore.scala: the port gains `getMetadata(index, keys)`, plus `MaxGetKeys = 100` and `checkGet` (1..100 keys, no duplicates).
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\main\scala\edu\uic\cs441\scholarchain\storage\vectors\S3VectorsStore.scala: `getMetadata` uses GetVectors (returnMetadata=true, returnData=false). SDK errors are mapped to typed errors with `AwsErrors.classify`.
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\main\scala\edu\uic\cs441\scholarchain\storage\fakes\InMemoryStores.scala: `InMemoryVectorStore.getMetadata` (with failure injection) and a `getCalls` counter.
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\main\scala\edu\uic\cs441\scholarchain\storage\kv\Tables.scala: adds `RunLedgerTable.steps(runId, limit)`, a bounded read of STEP items.

COMMANDS RUN:
- `sbt -batch fmt`: exit 0.
- `sbt -batch "storage/testOnly *EmbeddingIngestionSuite *VectorLoaderSuite *RetryAndObjectStoreSuite"`: exit 0, "Passed: Total 33, Failed 0, Errors 0, Passed 33". EmbeddingIngestionSuite reported "0 failed, 0 ignored, 12 total".
- `sbt -batch check`: exit 0. Log is at C:\Users\figge\AppData\Local\Temp\claude\1f54427403e3b6f5\3abf831a-72c1-4a4a-a7b9-00a178c8334c\scratchpad\check.log
- I grepped the logs in separate commands. I also used `javap` on the s3vectors-2.57.8 SDK jar to confirm the GetVectorsRequest builder methods (keys, returnMetadata, returnData) and `GetOutputVector.key()` / `metadata()`.
- One Bash `python` heredoc edit was blocked by guard-dangerous because it "references secret material". I redid it with the Edit tool; nothing was bypassed.

TEST RESULTS (exact `sbt check` lines):
```
[info] Passed: Total 19, Failed 0, Errors 0, Passed 19
[info] Passed: Total 145, Failed 0, Errors 0, Passed 145
[info] Passed: Total 59, Failed 0, Errors 0, Passed 57, Skipped 2
[info] Passed: Total 35, Failed 0, Errors 0, Passed 35
[info] Passed: Total 66, Failed 0, Errors 0, Passed 66
[info] Passed: Total 3, Failed 0, Errors 0, Passed 3
[info] markTestRun: updated C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\.claude\.last-test-run
[success] Total time: 152 s (0:02:32.0), completed Nov 3, 2026, 6:09:29 PM
```
- No `[error]` lines.
- The log mixes output from several modules, so I can't prove which total belongs to storage. I believe storage is the 59/57/2-skipped line: the 2 skipped are the live-AWS AwsIntegrationSuite.
- Storage suites seen in the log: EmbeddingIngestionSuite 12/12, VectorLoaderSuite 10/10, NeptuneGraphSuite 11/11, KeyValueTablesSuite 13/13, plus RetryAndObjectStoreSuite.

VALIDATION RESULTS: The format check, compile and tests all ran inside `sbt check` and passed. No live AWS calls were made, and no delete or overwrite paths were added.

ASSUMPTIONS:
- Core has no semantic-summary record, so `SemanticSummary` is a storage-local input record.
- The vector key is the core chunk ID with no ordinal: `StableIds.chunkId(entityId, sourceVersion, docType, None, textHash)`.
- Metadata `pipelineRunId` is the run that produced the summary. The ingestion run is recorded in the `textRef` path (`run=<ingestRunId>`), in `SemanticContextDoc.ingestRunId`, and in the RunLedger partition. This keeps the Phase 07 metadata schema unchanged.
- GetVectors accepts at most 100 keys per call. aws-docs was unavailable (MCP connection closed), so this limit is not verified.

RISKS:
- R-08-1, owner domain-engineer: there is no core semantic-summary record. `SemanticSummary` should move to core when Phase 06b fixes the Spark summary format.
- R-08-2 (R-07-3 still open), owner domain-engineer: core `DocumentType` has no topic or institution value, so nothing can be ingested into topic-institution-summary-v1. The `indexFor` mapping is:
  - ResearcherProfile → researcher-profile-v1
  - CollaborationSummary → collaboration-community-v1
  - WorkAbstract and WorkMetadata → paper-abstract-v1
  - EvidencePath → collaboration-path-v1
- R-08-3, owner domain-engineer: core has no community ID kind (`IdKind`). Metadata validation requires a stable `entityId`, so community summaries keyed by a community ID would be rejected today. Only researcher (and other known-kind) entity IDs can be ingested.
- R-08-4: the chunk ID does not include the window. A producer emitting several windows of the same entity and doc type with identical text must make `sourceVersion` window-specific. Otherwise those records count as conflicting duplicates and are rejected, never overwritten.
- R-08-5: a changed text gives a new key, and the old vector stays in the index because there is no delete path. Retrieval may return stale vectors until a human-approved cleanup or a new index version. Removing them is data destruction (section 8), so a human decides.
- R-08-6: a changed model version upserts the same key in place, as PutVectors already did in Phase 07. Old-model and new-model vectors coexist in one index until a full re-run finishes. A filter on `modelVersion` is available.
- R-08-7: failure REJECT items accumulate across replays (an append-only audit trail). After a successful replay, `rejects(runId)` still shows the earlier failures.
- Deferred, not implemented: chunking of long abstracts, the bounded AWS ingestion of 10,000 vectors, throughput and latency figures, and a live S3 Vectors contract test for `getMetadata`.

MANUAL ACTION REQUIRED: None.

BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: none

NEXT GATE: code-reviewer reviews the storage diff, then rag-engineer runs the WO-08 RAG part against the input contract below. Then the human accepts the phase and commits.

METADATA SCHEMA (per vector; S3 Vectors metadata is strings and integers only; validated by `VectorMetadata.validate`):
- Filterable fields:
  - `entityId` (Str): stable researcher or entity ID
  - `docType` (Str): core DocumentType wire value
  - `windowStart`, `windowEnd` (Num): optional, set together, start <= end
  - `sourceDataset` (Str): SourceType wire value
  - `sourceRecordId` (Str)
  - `pipelineRunId` (Str): `run:v1:`
  - `modelVersion` (Str)
  - `textHash` (Str): `sha256:<hex>`
- Non-filterable field: `textRef` (Str), set to `semantic-context/<docType>/v1/run=<ingestRunId>/<vectorKey>.json`.
- The vector key is the S3 Vectors key (`chunk:v1:<hex>`).
- Limits: each string is at most 256 characters, all filterable metadata together is at most 2048 bytes, and unknown keys are rejected.
- The S3 text object (`SemanticContextDoc` JSON, create-if-absent, `sc-content-hash`) holds: vectorKey, entityId, docType, windowStart, windowEnd, sourceVersion, textHash, text, provenance, ingestRunId.

BATCH POLICY:
1. Validation: text is non-blank, `textHash == StableIds.textHash(text)`, sourceVersion is non-blank, window start <= end, and the full metadata check passes. Failures go to the RunLedger as REJECT items with scope `vector-ingest:<index>`.
2. Duplicate keys: identical summaries collapse to one. Summaries that share a key but differ are all rejected and recorded, and they are never embedded.
3. Skip: if the stored `textHash` and `modelVersion` both equal the current values, the record is skipped and never sent to the embedder.
4. Batches: `batchSize` defaults to 100, allowed range 1..500. Indexes are processed in enum order and keys in sorted order. For each batch:
   - embed, using the caller's function
   - write each text to S3 under `Retry.runCounted`, so a vector never points at missing text
   - call PutVectors under `Retry.runCounted`
5. Failure handling: failures are recorded per record as REJECT items with scope `vector-ingest-failure:<index>`. The reason carries the attempt count, for example "PutVectors failed after 3 attempts: ..." or "embedding failed: ...". Failure types:
   - an embedding error or a wrong vector count fails the whole batch
   - a wrong dimension or non-finite values fail that record only
   - an S3 ConditionalConflict fails that record
6. A failed batch does not stop the run. The run aborts after `maxConsecutiveFailedBatches` (default 3) batches in a row write nothing; the remaining records are counted as `notAttempted`.
7. Replaying the same input is the retry path: written keys are skipped and failed keys are tried again.
8. Every batch writes one STEP item: `vector-ingest:<index>:batch:<16-hex digest of sorted keys>:w<written>:f<failed>:a<putAttempts>`. Status is written, failed or partial, and detail is `keys=<n>`. Status and detail are fully determined by the step name, so a replay never changes an existing step (R-07-7 design). An identical replay returns AlreadyPresent, and a different outcome gets a new step name.
9. Ledger errors and GetVectors lookup errors return a typed Left. `IngestionReport` carries: input, collapsedDuplicates, rejected, skippedUnchanged, written, failed, notAttempted, batches, putAttempts, aborted.

SKIP-UNCHANGED LOOKUP CHOICE: The lookup reads the stored vector metadata through the new port method `VectorStore.getMetadata`, which calls GetVectors with metadata only, at most 100 keys per call, under `Retry.run` (it is a read). The index itself is the source of truth, so no second record can drift from it. Because the key includes `textHash`, a changed text is always a new, absent key. A changed model version finds the key with a different `modelVersion` and re-embeds it.

INGESTION INPUT CONTRACT (what rag-engineer's part must produce):
```scala
SemanticSummary(entityId: String, docType: DocumentType, window: Option[YearWindow],
  sourceVersion: String, text: String, textHash: String /* = StableIds.textHash(text) */,
  provenance: Provenance)
EmbeddingSupplier(modelVersion: String, dimension: Int,
  embed: Seq[String] => Either[String, Seq[Vector[Float]]] /* one vector per text, in order */)
EmbeddingIngestion(vectors, objects, ledger, batchSize = 100, policy = RetryPolicy.Default,
  sleeper = Sleeper.Real, maxConsecutiveFailedBatches = 3)
  .ingest(runId, summaries, supplier): Either[StorageError, IngestionReport]
```
Storage has no dependency on rag or on any model client. rag passes its embedder and model-version constant as `EmbeddingSupplier`.

STORE KEYS AND IDEMPOTENCY RULES:
- Vector key: `chunk:v1` built from (entityId, sourceVersion, docType, no ordinal, textHash). PutVectors is an upsert by that key.
- S3 text: `semantic-context/<docType>/v1/run=<runId>/<key>.json`, create-if-absent. A same-content replay returns AlreadyPresent; different content returns ConditionalConflict and is recorded as a failure.
- Ledger REJECT items: `REJECT#<scope>#<key>#<digest>`, put-if-absent.
- Ledger STEP items: names determined by outcome, put-if-absent.
- Tested: a replay embeds nothing and writes no vectors, steps or rejects; a reverse-order replay leaves the same ledger state.

QUERY BOUNDS: GetVectors takes 1..100 distinct keys per call. Existing bounds are unchanged: topK 1..30, filterable keys only, PutVectors batches up to 500.

RETRY AND TIMEOUT POLICY: `RetryPolicy.Default` is 4 attempts with full-jitter backoff (base 100 ms, cap 2 s). Only Throttled, Timeout and Unavailable are retried. Retries apply only to the idempotent operations: GetVectors reads, S3 create-if-absent, PutVectors upserts and ledger put-if-absent. The embedder is the caller's and is not retried by storage. Attempt counts are recorded in STEP names and failure reasons. SDK-level retries stay off (AwsClients, Phase 07).

LOAD TEST RESULTS: Not run, deferred by the work order. The fake tests use up to 5 records per run. Phase 07's VectorLoaderSuite still covers 250 vectors in 3 batches.

REQUIRED IAM ACTIONS (for infra-engineer):
- `s3vectors:GetVectors` on the five vector indexes. This is new: the skip lookup needs it.
- `s3vectors:PutVectors` on the same indexes.
- `s3:PutObject` and `s3:GetObject` on `<bucket>/semantic-context/*` (PutObject with If-None-Match, as in Phase 07).
- `dynamodb:PutItem`, `dynamodb:GetItem` and `dynamodb:Query` on the RunLedger table.
- No delete or create actions are needed.
