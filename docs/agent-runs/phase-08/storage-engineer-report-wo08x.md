> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `3abf831a-72c1-4a4a-a7b9-00a178c8334c`, subagent transcript `agent-a5c18b0fd00b9e9cc`, report delivered 2026-11-04T01:37:59Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE
OWNER: storage-engineer
WORK ORDER: WO-08x step 2. Make `EmbeddingIngestion.indexFor` total and forward-compatible with the two DocumentType values core is adding (topic-summary, institution-summary). Rewrite the routing test. Confirm the other DocumentType and IdKind uses in storage adapt. Add a test that a `cocomm:v1:` entityId passes VectorMetadata validation. Closes R-08-2 / R-07-3 together with domain-engineer.

FILES CREATED: none

FILES MODIFIED:
- C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\main\scala\edu\uic\cs441\scholarchain\storage\vectors\EmbeddingIngestion.scala
- C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\storage\src\test\scala\edu\uic\cs441\scholarchain\storage\EmbeddingIngestionSuite.scala
(I did not touch modules/core/**. domain-engineer's uncommitted core changes are still in the tree as they were.)

New signature and routing (companion object `EmbeddingIngestion`):
```scala
val Routes: Map[String, VectorIndex]                          // keyed by docType.wire
def routeWire(wire: String): Either[String, VectorIndex]      // Left = rejection reason
def indexFor(docType: DocumentType): Either[String, VectorIndex] = routeWire(docType.wire)
val UnroutedScope: String = "vector-ingest:unrouted"
```
The class constructor gets one new optional parameter at the end: `router: String => Either[String, VectorIndex] = EmbeddingIngestion.routeWire`. Existing positional calls still compile. The parameter is there so the reject path can be tested.

Routing table:
- researcher-profile -> researcher-profile-v1
- collaboration-summary -> collaboration-community-v1
- work-abstract -> paper-abstract-v1
- work-metadata -> paper-abstract-v1
- evidence-path -> collaboration-path-v1
- topic-summary -> topic-institution-summary-v1
- institution-summary -> topic-institution-summary-v1

The old code had a `match` on the enum cases. The new code has no match on DocumentType, so adding cases to core cannot cause E029 or MatchError.

How unknown types are rejected: `plan` routes first. A summary whose wire value is not routed gets `Left("no vector index is routed for docType '<wire>'")`. It is never embedded and gets no semantic-context S3 object. It appears in `IngestionReport.rejected` as (vectorKey, reason). It is recorded through the existing conditional `ledger.recordReject` as a RunLedger REJECT item with scope `vector-ingest:unrouted`, the summary's own `Provenance`, and the ingest runId. Rejects for routed summaries keep the scope `vector-ingest:<index wire>`. Reject groups are now written in order of scope string instead of index ordinal. That is still deterministic, and the stored items do not change. Replaying the same input leaves the same ledger state (tested).

rag compiles unchanged: grep found no reference to `indexFor` anywhere in modules/rag/**. rag compiled and its tests passed inside `sbt check` (for example `rag.SummaryTemplatesSuite finished: 0 failed, 0 ignored, 8 total`). I made no rag edits.

Check of other exhaustive matches in storage (grep for `case ...DocumentType.` and `case ...IdKind.` in modules/storage and modules/rag): the only ones were in the old `indexFor`, and they are gone now.
- VectorStore.scala:101 uses `DocumentType.values.exists(_.wire == d)`, so it accepts new values automatically.
- VectorStore.scala:116 uses `IdFormat.isAnyKnown`, which is `IdKind.values.exists(isValid(_, value))`. With core's new `Community` kind (hashed, prefix `cocomm`), `cocomm:v1:<64 hex>` passes. The new test confirms it.
- The other IdKind uses in storage (VectorLoader:45 Chunk, ObjectStore:108 Run, Tables:42/216/276, GraphQueries:91) check one specific kind each and do not match exhaustively.

COMMANDS RUN:
- `sbt fmt`: exit 0
- `sbt check`: exit 0 (first run)
- Law-2 check: I copied the new EmbeddingIngestion.scala to the scratchpad, wrote the HEAD version into its place, and ran `sbt "storage/testOnly edu.uic.cs441.scholarchain.storage.EmbeddingIngestionSuite"`: exit 1. I then restored the file and `cmp` confirmed it matched the copy ("restored").
- `sbt check`: exit 0 (second run, after the restore)
- read-only grep and git status/diff commands

TEST RESULTS:
- Second `sbt check`, exact lines:
  - `[info] Passed: Total 19, Failed 0, Errors 0, Passed 19`
  - `[info] Passed: Total 61, Failed 0, Errors 0, Passed 59, Skipped 2`
  - `[info] Passed: Total 155, Failed 0, Errors 0, Passed 155`
  - `[info] Passed: Total 16, Failed 0, Errors 0, Passed 16`
  - `[info] Passed: Total 66, Failed 0, Errors 0, Passed 66`
  - `[info] Passed: Total 35, Failed 0, Errors 0, Passed 35`
  - `[info] Passed: Total 3, Failed 0, Errors 0, Passed 3`
  - `[info] markTestRun: updated ...\.claude\.last-test-run`
  - `[success] Total time: 106 s (0:01:46.0), completed Nov 3, 2026, 7:37:02 PM`
- Suite line: `storage.EmbeddingIngestionSuite finished: 0 failed, 0 ignored, 14 total` (12 before, minus the old routing test, plus the rewritten one and two new ones).
- grep of the check log found no `[error]`, `[warn]`, or E029 lines.
- New and rewritten tests:
  1. "routing: total on wire values; topic and institution summaries share one index". Both wire values route to TopicInstitutionSummary. Every `DocumentType.values` entry gives Right (no throw). Every current type has a fixed route. `Routes` equals the expected table and covers all five indexes. `routeWire("grant-summary")`, `""`, and `"Topic-Summary"` give Left. It still ingests a CollaborationSummary into collaboration-community-v1. Nothing here needs the new enum cases to exist, so it passes now and after core adds them.
  2. "unrouted document type: REJECT with provenance, never embedded, replay-stable". An injected router rejects collaboration-summary. The test checks: exactly one written; rejected = (key, reason); the embedder saw only the routed text; one vector and one S3 object; the ledger REJECT has scope `vector-ingest:unrouted`, provenance `prov("r/2")`, and runId run2. A reversed replay leaves identical ledger state.
  3. "a core community ID (cocomm:v1) is a valid entityId; rag-local community:v1 is not". `validate` gives Nil for `cocomm:v1:<hex>`, gives `List("entityId is not a stable ID")` for `community:v1:<hex>`, and gives one problem for uppercase hex. End to end, a CollaborationSummary keyed by the cocomm ID is written to collaboration-community-v1 with that entityId.
- Law 2 result against the old code: the new suite does not compile. `[E008] Not Found Error: ...EmbeddingIngestionSuite.scala:274:25 value routeWire is not a member of object ...EmbeddingIngestion` (same error at :278:25), and an error at :283:44 on `EmbeddingIngestion.indexFor(d).isRight`, because the old `indexFor` returned a bare `VectorIndex`. So the new test fails without the change, as a compile failure. Behaviorally, the old `indexFor` had no route for "topic-summary" at all. I did not reproduce the MatchError, because that needs the enum cases in core, which I may not touch.

VALIDATION RESULTS: `sbt check` passed twice. The final run came after the law-2 swap was undone, so `.last-test-run` matches the final tree. git status shows only my two storage files plus domain-engineer's three core files changed.

ASSUMPTIONS:
- Wire values "topic-summary" and "institution-summary" match exactly what domain-engineer will add (taken from the work order).
- Changing `indexFor`'s return type to Either is acceptable because nothing outside storage calls it. The only other caller was the storage test.

RISKS:
- Test 3 (cocomm entityId) depends on domain-engineer's uncommitted `IdKind.Community` in core. If core's change is reverted or committed after this one, that test fails. These storage changes should land in the same commit as the core change, or after it.
- When the two DocumentType values land, test 1's `DocumentType.values.foreach(isRight)` loop also covers them. Any other future type core adds without a route in `Routes` will make that loop fail on purpose: the signal to add a route. At runtime such a type is rejected and recorded, not thrown.

MANUAL ACTION REQUIRED: none. Commit these two storage files together with, or after, domain-engineer's core change.
BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: none
NEXT GATE: domain-engineer adds `TopicSummary` and `InstitutionSummary` to DocumentType and reruns `sbt check` (expect no E029 and no MatchError). Then code-reviewer.

STORE KEYS AND IDEMPOTENCY RULES: unchanged. The vector key is still the core chunk ID. A REJECT item key is `REJECT#<scope>#<key>#<digest>`, written conditionally. The new scope is `vector-ingest:unrouted`, which passes the safe-component check. Replay gives the same ledger state (tested).
QUERY BOUNDS: unchanged (GetVectors at most 100 keys per call, PutVectors batch at most 500).
RETRY AND TIMEOUT POLICY: unchanged. Rejection is a deterministic input error and is never retried.
LOAD TEST RESULTS: not run. Not in the scope of this short task, and no load path changed.
REQUIRED IAM ACTIONS (for infra-engineer): none new. The topic-institution-summary-v1 index already exists in the VectorIndex enum. Terraform must provide its physical index before topic or institution summaries are ingested live.
