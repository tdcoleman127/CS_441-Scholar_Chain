> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `3abf831a-72c1-4a4a-a7b9-00a178c8334c`, subagent transcript `agent-a49869eb417778e73`, report delivered 2026-11-02T22:14:43Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE
OWNER: code-reviewer
WORK ORDER: Phase 06a fast-track code review (docs/agent-runs/fast-track-phases-05-09.md, section 5). Reviewed the 4 untracked files of WO-06a against HEAD 2f0d1c9 on main. Time-boxed: CRITICAL and MAJOR findings only, at most 5.
FILES CREATED: none
FILES MODIFIED: none
COMMANDS RUN:
- Two attempts at a combined `cd ... && git status && find && wc` command and a `git -C ... status` command. guard-dangerous.sh blocked both (quoting rule; `git -C` was read as `git -c`). Neither ran.
- `git status --short` succeeded. Output: `?? modules/spark/src/main/scala/edu/` and `?? modules/spark/src/test/scala/edu/`. No tracked file is modified, so build.sbt and the constitutional files are untouched.
- Everything else used Read, Grep, and Glob: the 4 files in full; hadoop Teams.scala and Jobs.scala (wire format, pair emission, no team cap); ER Resolver.scala, Identifiers.scala, and HadoopCandidates.scala (scope and status wire values, conflict meaning); core StableIds and Wire; build.sbt (sparkAnalytics dependsOn).
- **I did not run sbt** (no check, compile, or test), as the work order told me, to avoid colliding with the concurrent Phase 07 storage build.
TEST RESULTS: Not run (sbt was excluded by the work order). I have not observed whether PartASuite passes or fails.
VALIDATION RESULTS: Static review only.
- Module boundaries hold. build.sbt:177-178 has `sparkAnalytics.dependsOn(core, entityResolution)`. Main sources import only core, Spark, and `org.apache.hadoop.fs.Path` (a Hadoop FS API, not a hadoop job class). The test imports `er.*`, which is allowed.
- Ownership holds. All 4 paths are under `modules/spark/**` (spark-engineer).
- Wire contracts match:
  - Hadoop AuthorPaperRecord and MentionPairCandidate field names match (Teams.scala:47-72).
  - Pairs are emitted for every team with no cap (Jobs.scala:168-171, Teams.scala:127-128), so the `W_r + excl = T_r` invariant is sound on real input.
  - ER scope values "mention"/"work" and status wire values match.
- Implementer claims checked:
  - No hadoop-module import: holds.
  - Provenance columns on mention map, researchers, works, authored, excluded pairs, and edges: hold.
  - Existing run dir fails the run: holds (PartA.scala:129-130, `create(p, false)`).
  - 16 invariants written to invariants.json: holds (counted 16).
  - CC fails closed at ccMaxIterations: holds (ConnectedComponents.scala:36-39).
  - Unresolved pairs never merge: holds (only accepted mention-scope links feed the identity CC, PartA.scala:158-160).
  - "No driver-side collect of graph data": does not hold (F1).

VERDICT: REQUEST_CHANGES

FINDINGS (ranked):

F1. MAJOR: a broadcast hint pulls a graph-scale identity table onto the driver.
- Location: modules/spark/src/main/scala/edu/uic/cs441/scholarchain/spark/PartA.scala:216-224
- Code:
  `.join(F.broadcast(clusters.select("anchorMentionId","researcherId","identityStatus","clusterSize")), Seq("anchorMentionId"))`
- Why it breaks: `clusters` has one row per identity cluster. With few accepted links (the abstain-stub adjudicator, proxy features), that is roughly one row per mention. An explicit broadcast hint ignores `autoBroadcastJoinThreshold`. Spark builds a broadcast by collecting the build side to the driver (BroadcastExchangeExec runs `executeCollectIterator`), then ships a full copy to every executor.
- This contradicts the work order ("Never collect the graph on the driver"), the file's own claim at PartA.scala:51 ("Nothing but single-row aggregates and small grouped counts reaches the driver"), and the implementer's report.
- Failure input: a full DBLP authorpapers input, about 20M mentions, mostly singleton clusters. That is about 20M rows of two 75-80 character hashed IDs plus status and size, several GB. Expected result: driver OOM, or a failure on `spark.driver.maxResultSize` (default 1g) or the 8 GB broadcast limit, during job 1. The 21-row test fixture cannot show this.
- Fix direction: drop the hint and let a shuffle join happen.
- Owner: spark-engineer.

F2. MAJOR: conflicted clusters are over-merged, overriding ER's rule that a conflict never merges.
- Location: modules/spark/src/main/scala/edu/uic/cs441/scholarchain/spark/PartA.scala:170-205 (cluster formation and the `conflicted` flag), 306-334 (AUTHORED), 494-567 (metrics). The test locks this behavior in at PartASuite.scala:25 and 382: X {x8,x9,x10} is one researcher with P=3.
- ER says at Identifiers.scala:19: "A pair with any conflict never merges (it becomes a conflict output)". Spark takes the transitive closure of accepted links. When a closure joins the two sides of an ER conflict pair, Spark only labels the cluster `conflicted`. It still gives every member one researcherId, writes AUTHORED rows attributing both people's works to that ID, and emits publicationCount, totalCoauthorOccurrences, and maximumCoauthorsOnOnePaper over the merged identity.
- The AUTHORED rows (PartA.scala:322-332) carry no identityStatus. A consumer of AUTHORED alone, such as a Neptune loader, sees an unflagged edge.
- Failure input: accepted m1~m2 and m2~m3, plus conflict m1-m3 (disjoint ORCIDs, or the F1 same-work rule). Output: one researcher whose authored set is the union of two different people's works, and window metrics computed over that union.
- This goes beyond the declared R-06a-1, which covers only the anchor rule: a match-merge policy is being decided in Spark against ER's stated invariant.
- Fix direction: implementation by spark-engineer. Whether to split conflicted clusters (for example, keep the conflicted members as singletons) or keep flag-only is a match-policy decision. Route it to entity-resolution-engineer and then the human before spark-engineer changes code.

No other CRITICAL or MAJOR findings held up when I re-read the code.

ASSUMPTIONS:
- DBLP-scale volumes (tens of millions of author mentions) are the intended full-corpus target, even though current runs are bounded samples.
- The Spark version in use builds broadcast relations by driver collection (true for Spark 3.x).
- Hadoop writes Option[Int] years as nullable JSON values, the same upickle.default codec that core Wire uses. The test fixture relies on this for WorkRecord years.

RISKS (below the reporting bar or not verified; not findings):
- Invariant tests are weak. The invariant-failure path (non-zero invariant, then exit 3) has no test. PartASuite only asserts `failures == Nil`, so an invariant query that always returned 0 would still pass. Separately, `pair-accounting` (PartA.scala:420) can never be non-zero: kept and excluded split on `exclusionReason` null versus not null.
- A run that fails its invariants still writes all Parquet outputs and manifest.json under the run directory. Only invariants.json and exit code 3 mark it as bad. Phase 07 loaders should be told to gate on invariants.json.
- Misleading excluded rows. For `unresolved-endpoint` rows, Spark's `least`/`greatest` skip nulls, so `researcherLow == researcherHigh ==` the resolved side (PartA.scala:379-380). These rows look like self-pairs in excluded-pairs output.
- PartAMain argument errors. A non-integer `--cc-max-iterations`, `--shuffle-partitions`, or `--attempt` throws NumberFormatException instead of the documented exit 2 (PartA.scala:720-721, 731).
- `dropDuplicates` on mentionId, workId, and the kept pair keys (PartA.scala:143, 284, 416) keeps an arbitrary row when duplicates differ. The counts expose this, but it is nondeterministic.
- Declared risks R-06a-1 through R-06a-9 were not re-reported. On R-06a-9: the build output directory is `target/scala-3.3.8`. The Scala 2.13 artifact compatibility with EMR remains unverified.

MANUAL ACTION REQUIRED: none from the reviewer. The human should decide the conflicted-cluster policy in F2.
BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: An `sbt test` or `sbt check` result for PartASuite. I did not run it, by instruction, so test pass or fail is unobserved.
NEXT GATE: The orchestrator routes F1 to spark-engineer, and F2 to entity-resolution-engineer (policy), the human (decision), then spark-engineer (implementation). After the repair and a green `sbt check` once Phase 07's build is idle, run a fresh code-reviewer pass.

Relevant files:
- C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\main\scala\edu\uic\cs441\scholarchain\spark\PartA.scala
- C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\main\scala\edu\uic\cs441\scholarchain\spark\ConnectedComponents.scala
- C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\main\scala\edu\uic\cs441\scholarchain\spark\Support.scala
- C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\test\scala\edu\uic\cs441\scholarchain\spark\PartASuite.scala
- C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\entity-resolution\src\main\scala\edu\uic\cs441\scholarchain\er\Identifiers.scala (line 19, the ER never-merge rule)
