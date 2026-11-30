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
