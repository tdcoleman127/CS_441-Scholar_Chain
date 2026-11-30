> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `3abf831a-72c1-4a4a-a7b9-00a178c8334c`, subagent transcript `agent-a16b5fa094de07852`, report delivered 2026-11-02T23:16:35Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE
OWNER: code-reviewer
WORK ORDER: Phase 07 fast-track code review (docs/agent-runs/fast-track-phases-05-09.md, section 5). Scope: the 20 untracked files under modules/storage/src/** (WO-07, storage-engineer). I left out modules/spark/** (Phase 06a, still being repaired). The review is time-boxed: CRITICAL and MAJOR only, at most 5 findings.
FILES CREATED: none
FILES MODIFIED: none
COMMANDS RUN:
- `git status --porcelain --untracked-files=all modules/storage`: listed 20 untracked files (14 main, 6 test). No tracked storage file is modified.
- Read every file in scope in full, plus the core `Validator[CoauthorEdge]` and helpers in modules/core/.../validation/Validators.scala to confirm reject reasons.
- Grep of the storage imports for hadoop, spark, rag, services, entity-resolution and org.apache: no matches.
- I did NOT run sbt (no check, compile, or test), as the work order asked, because the concurrent Phase 06a spark repair is using sbt.
TEST RESULTS: Not run (static review only; no sbt). I have no compile or test evidence for this change set.
VALIDATION RESULTS: Not applicable (no Terraform or scripts in scope).
ASSUMPTIONS:
- The change set is only the untracked modules/storage/src/** files. HEAD 2f0d1c9 is the last accepted commit.
- Spark output order is not stable across replays of the same run, so load inputs can arrive in a different order.
RISKS (verified but below MAJOR, or not reportable under the time box):
- S3ObjectStore.scala:43-44, 60-65: a 409 (a conditional write already in progress, e.g. our own timed-out first attempt) runs HeadObject. If the object is not yet committed, HEAD returns 404, which `AwsErrors.classify` maps to `Failed` (not retryable). A lost-response retry therefore fails the run instead of resolving. This fails closed: no data loss.
- Tables.scala:124-128: `rejects(runId, limit)` queries the whole RUN# partition, so MANIFEST takes one slot, and then filters. It silently truncates past `limit` and has no pagination.
- GraphQueries.scala:78-85 vs InMemoryStores.scala:184-191: the path template orders only by `length(p)`, so equal-length ties under LIMIT come back in any order. openCypher matching repeats relationships, not nodes, so a depth-4 path such as a-x-y-a-b can be returned, but the fake never revisits a node. The fake's deterministic results do not reflect real Neptune output. This is mitigated for now because no live executor exists (declared risk 4).
- None of the implementer's declared open risks (1 to 7) is raised in severity.
- Claims checked and holding: the module dependency boundaries; If-None-Match `*` with a HEAD hash compare on 412; `attribute_not_exists(pk)` + ALL_OLD with a hash compare; `updateIfVersion` and `transition` are not retried; Retry retries only Throttled, Timeout and Unavailable; `doNotRetry` on the SDK clients; constant openCypher templates with every value passed as a `$param`, IDs format-checked, depth taken from a precomputed vector; the live suite needs all four env vars and does create-if-absent only; bulk-load CSV rows are sorted and deterministic.
MANUAL ACTION REQUIRED: none
BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: none (I did not run sbt, by instruction; the orchestrator should get `sbt check` output from storage-engineer before accepting)
NEXT GATE: storage-engineer repairs F1 to F3, each with a feature test under modules/storage/src/test/** that fails without the fix. Then `sbt check`, then code-reviewer re-review.

VERDICT: REQUEST_CHANGES

FINDINGS (ranked):

F1. MAJOR: the Neptune bulk-load writer aborts on its own rejects (the idempotency key for rejects is not unique)
- Files:
  - modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/graph/NeptuneBulkLoad.scala:88-98 and :138-143 (one BulkLoadReject per bad record, keyed only by (scope, id)).
  - Same file, :227-233 (the writer calls `recordReject` for each, before any file).
  - modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/kv/Tables.scala:40-41, 100-106 (sk = `REJECT#<scope>#<key>`; the contentHash covers reason and provenance).
- Failure input: the suite's own plan `NeptuneBulkLoad.plan(input(Seq(ab, conflict, badId, inverted)))` (NeptuneGraphSuite.scala:80-83), passed to `NeptuneBulkLoadWriter.write`.
  - `badId` gets key `bc.edgeId`, reason IdMismatch, provenance `edge/<alice>/<bob>`.
  - `inverted` gets the same key `bc.edgeId`, but the reason is a researcherLow/researcherHigh order error (Validators.scala:228, 255) and the provenance is `edge/<bob>/<carol>`.
  - The first `recordReject` returns Written. The second hits the same pk/sk with a different hash and returns `Left(ConditionalConflict)`.
  - The writer returns Left, and no CSV, evidence file, or manifest is written.
- The same happens for any two conflicting duplicates with different provenance. Example: two CanonicalResearcher records with the same researcherId, a different displayName, and a different sourceRecordId (NeptuneBulkLoad.scala:95-96).
- Impact: a valid load is blocked by its own reject bookkeeping, and the provenance of the second rejected record is never stored. The test at NeptuneGraphSuite.scala:77-88 only inspects the plan and never writes it, so it passes even though the write path is broken.
- Owner: storage-engineer.

F2. MAJOR: a vector reload is not idempotent when the conflicting duplicates arrive in a different order, and their provenance is dropped
- File: modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/vectors/VectorLoader.scala:60-70. `rejects` is `distinctBy` key, so the recorded `RejectRecord` takes its provenance from whichever conflicting record comes first in the input.
- Failure input: records A and B share one chunk:v1 key but differ in `data` and in metadata `sourceRecordId` (r/1 vs r/2).
  - `load(runId, idx, Seq(A, B))` records a reject with provenance r/1.
  - Replaying the same run with `Seq(B, A)` builds a reject with provenance r/2. That hits the same `REJECT#vector:<index>#<key>` sk with a different hash, returns `Left(ConditionalConflict)`, and aborts the load before any batch is written.
- Impact:
  - It breaks the "idempotent reload" requirement whenever producer order changes.
  - It contradicts the claim that all conflicting duplicates are recorded with provenance: B's provenance is never recorded.
  - VectorLoaderSuite.scala:57-76 cannot catch this, because `clash` and `clashOther` share identical metadata and provenance.
- Owner: storage-engineer.

F3. MAJOR: `RunLedgerTable.putStep` reports a different status as a safe replay
- Files:
  - modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/kv/Tables.scala:92-98: status is passed as a TableItem attribute, outside `payload`.
  - modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/kv/KeyValueStore.scala:38, 48: `contentHash` = hash(payload) only.
  - DynamoDbKeyValueStore.scala:79-83 and InMemoryStores.scala:56-57 decide replay versus conflict on that hash alone.
- Failure input: `putStep(RunStep(runId, "parse", "d"), "running")` returns Written. Then `putStep(RunStep(runId, "parse", "d"), "failed")` returns `Right(AlreadyPresent)`, and the stored status stays "running".
- Impact:
  - A caller is told a run-ledger step status was recorded when it was silently dropped, which is exactly the "different content treated as identical replay" hole.
  - No step-transition path exists either, so a step's status can never change.
  - `putStep` has no test.
- Fix direction (for the owner): include status in the hashed payload, or route step-status changes through a versioned transition.
- Owner: storage-engineer.

No CRITICAL findings. I verified no query-injection path, no retry of a non-idempotent call, no gated test that runs or touches AWS by default, no secrets, and no delete or overwrite path.
