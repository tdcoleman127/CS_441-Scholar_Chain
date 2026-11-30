> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `3abf831a-72c1-4a4a-a7b9-00a178c8334c`, subagent transcript `agent-a89836dc78f9221ce`, report delivered 2026-11-04T01:26:31Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: BLOCKED-ON (partial). Part 1, the community IdKind (R-08-3 in core), is COMPLETE and `sbt check` is green. Part 2, the topic and institution DocumentType values (R-08-2 / R-07-3), is not landed. I added the values, ran a probe, saw storage fail, and reverted them. Storage needs to change first. Details below.

OWNER: domain-engineer

WORK ORDER: WO-08x, short core contract task (fast track): a community IdKind plus topic and institution DocumentType values. Closes R-08-3 and R-08-2 / R-07-3 from docs/agent-runs/phase-08/human-gate.md.

FILES CREATED:
- C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\core\src\test\scala\edu\uic\cs441\scholarchain\core\ids\CommunityIdSuite.scala (10 tests)

FILES MODIFIED:
- C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\core\src\main\scala\edu\uic\cs441\scholarchain\core\ids\IdFormat.scala: new `case Community extends IdKind("cocomm", Set.empty)` at line 69, added after ContentHash so no existing ordinal changes. The doc comment is updated.
- C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\core\src\main\scala\edu\uic\cs441\scholarchain\core\ids\StableIds.scala: formula table entry at line 28. `communityId` at line 169.
- Enums.scala was changed for the probe and then reverted. Its final state is identical to HEAD (git status shows only the 3 paths above).

COMMANDS RUN:
1. `sbt -batch "storage/testOnly *EmbeddingIngestionSuite"`, with TopicSummary and InstitutionSummary temporarily added. Exit 1 (observed):
   - `[warn] -- [E029] Pattern Match Exhaustivity Warning: ...storage\vectors\EmbeddingIngestion.scala:72:53 ... It would fail on pattern case: TopicSummary, InstitutionSummary`
   - `==> X ...EmbeddingIngestionSuite.routing: each core document type maps to a vector index; none to topic-institution ... scala.MatchError: TopicSummary`
   - `[error] Failed: Total 12, Failed 1, Errors 0, Passed 11`
   - I then reverted the DocumentType addition.
2. `sbt -batch fmt`: exit 0, `[info] scalafmt: Reformatted 1 Scala sources`, `[success]`.
3. `sbt -batch check`: exit 0.

TEST RESULTS (exact `sbt check` result lines, observed):
- `[info] Passed: Total 19, Failed 0, Errors 0, Passed 19`
- `[info] Passed: Total 59, Failed 0, Errors 0, Passed 57, Skipped 2`
- `[info] Passed: Total 16, Failed 0, Errors 0, Passed 16`
- `[info] Passed: Total 155, Failed 0, Errors 0, Passed 155`
- `[info] Passed: Total 3, Failed 0, Errors 0, Passed 3`
- `[info] Passed: Total 35, Failed 0, Errors 0, Passed 35`
- `[info] Passed: Total 66, Failed 0, Errors 0, Passed 66`
- `[info] markTestRun: updated ...\.claude\.last-test-run`
- `[success] Total time: 99 s (0:01:39.0), completed Nov 3, 2026, 7:23:49 PM`

Per-suite results:
- `CommunityIdSuite finished: 0 failed, 0 ignored, 10 total`
- `EnumWireSuite ... 13 total`, 0 failed (the frozen DocumentType list is unchanged)
- `WireContractSuite ... 33 total`, 0 failed (frozen JSON goldens still match)
- `rag.SummaryTemplatesSuite ... 8 total`, 0 failed
- `rag.SemanticRetrievalSuite ... 8 total`, 0 failed (rag's "community summaries are rejected" test is still green)
- `storage.EmbeddingIngestionSuite ... 12 total`, 0 failed
- The `sbt check` output had no `[warn]` lines.
- Law 2: CommunityIdSuite uses `StableIds.communityId` and `IdKind.Community`, so it does not compile without the change.

VALIDATION RESULTS: core imports are unchanged (only java.*, scala.*, upickle/ujson, and typesafe config). No existing IdKind, DocumentType, wire value, or ID output changed. Frozen wire goldens are unchanged and pass.

ASSUMPTIONS:
- A singleton community (1 member) is valid, because label propagation can produce isolated vertices. An empty membership is rejected.
- `algorithmVersion` is hashed verbatim, not trimmed, the same way `policyVersion` is in coedge. Callers must encode any partition-affecting algorithm parameters in it.
- The window is required, not optional, matching rag's design and the per-window graph.
- No SchemaVersion bump. This adds a new formula and changes no existing formula or wire value.

RISKS:
- Behavior widening in storage, automatic and intended: `VectorStore.scala:116` (`IdFormat.isAnyKnown`) and evidence `subjectId` validation now accept `cocomm:v1:<hex>`.
- Changing the community formula from here on is a schema-version change, enforced by the golden test.
- The DocumentType part has an ordering problem. Storage cannot add match cases for values core has not added yet, and core cannot add them without a storage MatchError. See the proposed sequence below.

MANUAL ACTION REQUIRED: The orchestrator or human needs to pick the sequencing for the DocumentType values (below).

BLOCKED-ON OWNER: storage-engineer (for the DocumentType values only)

BLOCKED-ON EVIDENCE: The probe above. With the two new values, `EmbeddingIngestion.indexFor` at modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/vectors/EmbeddingIngestion.scala:72-77 is non-exhaustive. In this build that is a compile WARNING, not an error: scalacOptions has no -Werror or -Xfatal-warnings. At runtime it throws `scala.MatchError`, and EmbeddingIngestionSuite.scala:271-273 (`DocumentType.values.map(EmbeddingIngestion.indexFor)`) fails, so `sbt check` goes red.

Proposed sequence:
1. storage-engineer makes `indexFor` total and forward-compatible before core adds the values. For example, match on `docType.wire` with "topic-summary" and "institution-summary" going to `VectorIndex.TopicInstitutionSummary`, plus a default that returns a typed rejection instead of a MatchError. storage-engineer also rewrites the routing test at EmbeddingIngestionSuite.scala:271-273, which currently asserts that no type maps to topic-institution.
2. domain-engineer reruns and adds the two cases below. The diff is ready.

Alternative: the orchestrator runs both edits as one step and runs `sbt check` once at the end.

Proposed DocumentType values (not landed):
- `case TopicSummary extends DocumentType("topic-summary")`
- `case InstitutionSummary extends DocumentType("institution-summary")`
- Both are appended after EvidencePath. The EnumWireSuite frozen list grows by these two wire values, and tests are added for wire values, upickle round-trip, unknown-value rejection, and distinct chunk IDs per type.
- Why two values instead of one combined value:
  - Core's style is one entity type per value (researcher-profile, work-abstract, work-metadata).
  - Each value pairs with exactly one entityId kind (`topic:` or `institution:`).
  - The DocumentType-to-index mapping is already many-to-one (WorkAbstract and WorkMetadata both map to paper-abstract-v1). So two values feeding topic-institution-summary-v1 follows precedent, and the index name says nothing about how many document types feed it.
- `StableIds.chunkId` does not switch on DocumentType. It hashes `documentType.wire`, so it stays total, and new types give distinct chunk IDs. Nothing else in core matches on DocumentType; the only other use is the WireEnum codec, which is driven by `values`.

NEXT GATE: code-reviewer reviews the community IdKind. Then rag-engineer migrates to `StableIds.communityId`, and storage-engineer does pre-adaptation step 1 above. Then domain-engineer reruns to land the DocumentType values.

---

SAMPLE SERIALIZED RECORDS:
- Golden community ID (computed outside Scala with Python hashlib from the documented formula, then frozen in the test):
  - Inputs: algorithmVersion `label-propagation-v1`, window 2020-2024, members [`researcher:orcid:0000-0002-1825-0097`, `researcher:orcid:0000-0001-5109-3700`].
  - ID: `cocomm:v1:7411f02dc385490f0494033054c5f52aad9405fb8dcc46cbaa3a03ebad754431`
- Serialization: an EvidenceItem with a `cocomm:v1:` subjectId passes `Wire.encodeValidated` and `Wire.decode[EvidenceItem]`, and the decoded record equals the original. The JSON shape is the frozen evidence-item.json shape. I did not print that JSON, so I am not quoting it.

STABLE ID FORMULAS (new):
```
cocomm  cocomm:v1:H("scholarchain:coauthor-community:v1", algorithmVersion,
                    startYear, endYear, list(sorted distinct memberIds))

def communityId(algorithmVersion: String, window: YearWindow, memberIds: Seq[String]): Either[ValidationError, String]
```
Rejections:
- `InvalidField("algorithmVersion","must not be blank")`
- `InvalidYearWindow("window",s,e)` when start > end
- `InvalidField("memberIds","must not be empty")`
- `MalformedId("memberIds[i]","researcher",value)` for any non-researcher ID

`IdFormat.isValid(IdKind.Community, _)` uses the existing hashed-kind check (`cocomm`, `v1`, 64 lowercase hex), and `isAnyKnown` picks it up through `IdKind.values`.

Why these inputs: membership plus window plus algorithm version, member order and repeats ignored. Two runs that produce the same partition get the same ID. The label-propagation label is deliberately excluded. It depends on iteration order and tie-breaking, and when it is deterministic it is just a member's ID, which membership already covers. Spark 06b should compute the ID from the final member set per label and keep the label as an attribute.

Why prefix `cocomm` instead of `community`: it parallels `coedge` (tag `scholarchain:coauthor-edge:v1`). It also avoids a collision. With `community:v1:<hex>`, rag's existing rag-local IDs would become valid core IDs, rag's SemanticRetrievalSuite rejection test would flip, and `sbt check` would go red. A core test freezes that `community:v1:<hex>` is NOT a known ID. The domain tag also differs from rag's (`scholarchain:community:v1`), so equal inputs give different hashes.

All existing formulas are unchanged.

PAIR CANONICALIZATION RULE: Unchanged. ResearcherPair puts the two IDs in lexicographic order (low < high) and rejects self-pairs and inverted pairs. Community members use the same lexicographic order (sorted, distinct) before hashing.

CONFIGURATION PRECEDENCE: Unchanged and not touched by this work order (environment variables plus versioned HOCON through ConfigLoader).

SCHEMA VERSIONS: Unchanged.
- SchemaVersion.Current = 1, Supported = {1}
- ConfigCurrent = 1, ConfigSupported = {1}
- ResearcherIdentityCurrent = 1, ResearcherIdentitySupported = {1}
- IdFormat.HashedFormulaVersion = "v1"

The new `cocomm` kind is additive under v1.

---

DOWNSTREAM IMPACT LIST (not fixed; for the owners):

storage-engineer:
- modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/vectors/EmbeddingIngestion.scala:71-77 `indexFor`. Fine today. Once the DocumentType values land, it gets a non-exhaustive match: a compile warning plus a runtime MatchError. Pre-adapt as described above.
- modules/storage/src/test/scala/edu/uic/cs441/scholarchain/storage/EmbeddingIngestionSuite.scala:271-273, the routing test. It iterates all DocumentType values and asserts none maps to TopicInstitutionSummary. It throws MatchError and its premise flips when the values land.
- modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/vectors/VectorStore.scala:116, the entityId `isAnyKnown` check. It now accepts `cocomm:v1:` with no edit needed. Line 101, the docType wire check, will accept the new values automatically.

rag-engineer:
- modules/rag/src/main/scala/edu/uic/cs441/scholarchain/rag/semantic/SummaryTemplates.scala:23-24 (doc) and :86-99 `communityId`. Replace with `StableIds.communityId(algorithmVersion, window, memberIds)`, which returns Either; `communityProfile` at :212 must handle the Left. Rag already rejects empty or invalid members, consistent with core. The resulting entityIds change from `community:v1:` to `cocomm:v1:` with a different hash.
- modules/rag/src/test/scala/edu/uic/cs441/scholarchain/rag/SummaryTemplatesSuite.scala:123 (title "is not a core ID kind") and :136 (`startsWith("community:v1:")`). These must change when rag migrates.
- modules/rag/src/test/scala/edu/uic/cs441/scholarchain/rag/SemanticRetrievalSuite.scala:134-157. It asserts community summaries are rejected (written 2, rejected 1, CollaborationCommunity count 0). It flips once rag mints `cocomm` IDs. That is the intended R-08-3 closure, owned by rag.
- After the DocumentType values land, rag can add topic and institution summary templates.

spark-engineer (06b): No current references to communities or label propagation. Use `StableIds.communityId` for community IDs, per the label guidance above.

services, hadoop, entity-resolution, tests/**: No exhaustive matches on IdKind or DocumentType and no community references found. No impact. The only IdKind uses downstream are explicit `IdFormat.isValid(IdKind.X, ...)` calls, which are unaffected.
