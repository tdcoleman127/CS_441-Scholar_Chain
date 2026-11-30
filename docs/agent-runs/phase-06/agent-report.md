# Phase 06: agent report

This file collects the final report of every implementing agent in phase 06, verbatim, so that every phase folder has one `agent-report.md`. Reports are ordered by the time each was delivered (from its recovery header) or, where that is not recorded, by the commit that added the file; reports added in the same commit are listed by file name. Assembled on 2026-11-30 by the orchestrator from the report files already in this folder; no report text was changed. The individual files stay in this folder. Code-reviewer verdicts are in the `code-reviewer-report-*` files, and the human decision is in `human-gate.md`.

## Contents

1. [spark-engineer-report-wo06a.md](spark-engineer-report-wo06a.md), 2026-11-02T22:08:59Z (delivered)
2. [spark-engineer-repair1-report-wo06a.md](spark-engineer-repair1-report-wo06a.md), 2026-11-02T23:29:28Z (delivered)
3. [spark-engineer-report-wo06b.md](spark-engineer-report-wo06b.md), 2026-11-04T03:19:41Z (delivered)

Reviews in this folder: [code-reviewer-report-wo06a-round1.md](code-reviewer-report-wo06a-round1.md), [code-reviewer-report-wo06a-round2.md](code-reviewer-report-wo06a-round2.md), [code-reviewer-report-wo06b.md](code-reviewer-report-wo06b.md)

Other files in this folder: `commit.txt`, `human-gate.md`, `prompt.md`


---

## 1. spark-engineer-report-wo06a.md

> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `3abf831a-72c1-4a4a-a7b9-00a178c8334c`, subagent transcript `agent-aa41b2e1c03f1f7d3`, report delivered 2026-11-02T22:08:59Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE

Part A jobs 1 to 4 are in place in modules/spark. On the hand-checkable fixture, all 16 output invariants came out at 0 and every count, edge, metric and component matched the values I worked out by hand. `sbt check` passed with exit 0. No real Hadoop or ER outputs exist in the repo, so the only local run so far is the test fixture, not a sample-data run.

OWNER: spark-engineer

WORK ORDER: Phase 06a, fast track (docs/agent-runs/fast-track-phases-05-09.md, WO-06a), Session A. Part A jobs 1 to 4: canonical researchers and authorship, the temporal weighted coauthorship graph, per-researcher metrics, and connected components.

FILES CREATED:
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\main\scala\edu\uic\cs441\scholarchain\spark\PartA.scala (jobs 1 to 4, invariants, reports, run manifest, `PartAMain`)
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\main\scala\edu\uic\cs441\scholarchain\spark\ConnectedComponents.scala (connected components by repeated minimum-label passes over DataFrames)
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\main\scala\edu\uic\cs441\scholarchain\spark\Support.scala (input schemas, ID functions that call core StableIds, small driver-side file helpers, stage-metrics listener)
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\test\scala\edu\uic\cs441\scholarchain\spark\PartASuite.scala (2 tests)

FILES MODIFIED: none. Nothing outside modules/spark/** was touched; `git status` shows only the 4 new files.

COMMANDS RUN:
- `sbt -batch sparkAnalytics/compile`: succeeded ("compiling 3 Scala sources ... [success]").
- `sbt -batch sparkAnalytics/test`, first run: 1 failed. My test read `maximumCoauthorsOnOnePaper` as an Int, but it is a long. I fixed the test.
- `sbt -batch sparkAnalytics/test`, second run: "Passed: Total 2, Failed 0, Errors 0, Passed 2".
- `sbt -batch sparkAnalytics/scalafmt sparkAnalytics/Test/scalafmt`: reformatted 3 files, success.
- My first `sbt check` command was blocked by guard-dangerous.sh. A grep pattern in the same command line contained the marker task's name. I reran `sbt check` on its own.
- `sbt -batch check`: exit 0.

TEST RESULTS (exact `sbt check` lines observed):
```
[info] Passed: Total 19, Failed 0, Errors 0, Passed 19
[info] Passed: Total 145, Failed 0, Errors 0, Passed 145
[info] Passed: Total 66, Failed 0, Errors 0, Passed 66
[info] Passed: Total 2, Failed 0, Errors 0, Passed 2
[info] Passed: Total 35, Failed 0, Errors 0, Passed 35
[info] markTestRun: updated C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\.claude\.last-test-run
[success] Total time: 111 s (0:01:51.0), completed Nov 2, 2026, 4:07:27 PM
```
The Spark module has 2 tests:
1. Connected components on known graphs: empty, a 5-vertex path, a star, a 4-clique, and a disconnected graph with isolated vertices and a self-loop. It also checks that the job fails rather than writing partial labels when the iteration cap is hit.
2. The Part A end-to-end test, which checks jobs 2 to 4 exactly on the fixture, plus job 1 identity statuses, provenance, the manifest, and that a rerun refuses to overwrite. The fixture is described in the suite's doc comment. It is window 2020-2022 with 21 mentions and 11 works, covering a merge chain, a dangling accepted link, a work-scope link, a conflicted cluster, an unresolved pair, a self-pair, a duplicate on the same work, missing year, out-of-window, a missing work, and one malformed line.

VALIDATION RESULTS (local Spark run on the test fixture, `local[2]`, 4 shuffle partitions):
- **Graph counts:**
  - Researchers: 12 (4 merged, 1 conflicted, 7 singletons).
  - Works: 10. AUTHORED rows: 18 (2 mentions excluded because their work is missing; 1 mention collapsed into an existing researcher-work row).
  - Input pairs: 13. Kept: 7. Excluded: 1 each for unresolved endpoint, missing work, missing year, out of window, self-pair, and conflicted endpoint. Collapsed same-work duplicates: 1.
  - COAUTHORED_WITH edges: 5.
  - Researchers with metrics: 8.
- **Component counts:** 4 components, largest 4, largest-component fraction 0.5, 2 singleton researchers. Iterations: 3 for identity clustering, 2 for the graph.
- **Invariants:** all 16 are 0 (listed under OUTPUT INVARIANTS).
- **Run manifest:** runId `run:v1:9ce99a2016066f9ca162a2ab21462349b38d0f6948a90552c1642a9d97bedbc3`, 5 inputs, attempt 1.

ASSUMPTIONS:
- **Inputs are read by file format only**, with no imports from the hadoop module:
  - `<hadoop>/team-extract/authorpapers/part-*`: AuthorPaperRecord JSON
  - `<hadoop>/team-extract/pairs/part-*`: MentionPairCandidate JSON
  - `<hadoop>/dblp-extract/works/part-*`: core WorkRecord
  - `<er>/accepted.jsonl` and `<er>/conflict.jsonl`: ER ResolutionRecord (erdecision:v1), scope `mention`, members are mention IDs
- **ER assigns no researcher IDs.** So Spark forms identity clusters as the transitive closure of accepted mention links. Each cluster's ID is core `StableIds.scholarChainResearcherId(1, anchorDataset, anchorMentionId)`, where the anchor is the smallest mention ID in the cluster.
- **Conflicted clusters are flagged, never split.** A cluster becomes `conflicted` when a conflict record joins two of its own mentions. Its pairs are excluded from the graph and counted, but the researcher node and its metrics stay visible.
- **Unresolved pairs never merge.**
- **Year source:** a pair's year comes from the Hadoop pair record and an authorship's year from the work record. Pairs with no year are excluded and counted.
- **Provenance:**
  - Node, AUTHORED and excluded-pair rows keep the source dataset, source record ID, the upstream run ID (`sourcePipelineRunId`) and this run's ID (`pipelineRunId`).
  - Edges are aggregates. They carry `sourceDataset=scholarchain-pipeline` and `sourceRecordId=edgeId`, plus `supportingWorkIds`, `sourceDatasets` and `sourcePipelineRunIds` as the pointer back to source records.
- **Researcher input check:** `PartAMain` loads the core config through `ConfigLoader` and calls `IdUdfs.researcherId`, which rejects an unknown `sourceDataset` value instead of guessing one.

RISKS (open):
- R-06a-1, MAJOR, entity-resolution-engineer: the anchor rule for researcher IDs (smallest mention ID, with the mention ID as `anchorRecordId`) is decided in Spark. Core documents that choice as ER match policy. ER should own it and emit cluster anchors. If the rule changes, every researcher ID changes.
- R-06a-2, MINOR, entity-resolution-engineer / spark-engineer: accepted work-scope links are counted (`erAcceptedWorkLinksNotApplied`) but not applied, so duplicate works across sources are not merged. This is safe for DBLP-only input.
- R-06a-3, MINOR, hadoop-engineer / spark-engineer: the authorpapers input has no ORCID, so no `researcher:orcid:` IDs are produced.
- R-06a-4, MINOR, spark-engineer (Part B or later): connected components needs about one iteration per unit of component diameter, and each iteration ends with `localCheckpoint()`, which is not fault-tolerant on EMR. Long identity chains or large-diameter graphs need a reliable checkpoint directory or a large-star/small-star algorithm. The job fails closed at `ccMaxIterations`.
- R-06a-5, MINOR, spark-engineer: `supportingWorkIds` is stored inline with no size cap. A very prolific pair makes a large row. No stable pointer table yet.
- R-06a-6, MINOR, spark-engineer: the manifest input checksums fingerprint the file listing (relative path and byte length), not the file contents.
- R-06a-7, MINOR, spark-engineer: stage metrics come from an asynchronous SparkListener, so the last few events can be missing. Many small `count()` actions inflate the stage count (218 stages on the fixture).
- R-06a-8, carried from R-05-5: the Part A input path does not depend on ResolveMain's runtime; Spark reads its output files. But producing `accepted.jsonl` and `conflict.jsonl` still requires ResolveMain's single-JVM, single-file run, so R-05-5 still limits pipeline scale.
- R-06a-9, carried from the build.sbt COMPATIBILITY note: the job compiles against Spark's Scala 2.13 builds, but EMR's Spark is built for Scala 2.12. It is unverified on EMR.
- Output tables are Spark rows, not core `CoauthorEdge` or `ResearcherMetrics` wire records. The edge column names follow the iron law (jointPublicationCount and so on) rather than core's (coauthoredWorkCount, firstYear, lastYear). The mapping to core records belongs in Part B export or storage-engineer.

MANUAL ACTION REQUIRED:
- No sample-data run was done. The repo holds no Hadoop or ER outputs, and a run from a main class is out of my fence. To do one, run `PartAMain` through spark-submit on the Phase 04 sample outputs, with the ER outputs from ResolveMain on the Job 5 candidates and a config file that sets `graph.window-*` and `graph.policy-version`. Exit 3 means an invariant failed.

BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: none
NEXT GATE: code-reviewer review of the 4 new files under modules/spark/src/**, then the human gate. Part B (WO-06b) builds on these outputs.

JOB DAG:
1. Build the run manifest and run ID from the input listings and the config fingerprint.
2. Job 1, identity: read authorpapers (filter malformed rows, dedupe mention IDs). Read ER accepted links (mention scope), drop dangling links with semi-joins, and cluster mentions with connected components. Flag conflicted clusters with a conflict join. Compute researcher IDs, broadcast them, and build the mention-to-researcher map. Rank names per researcher to pick the display name and write researchers. Read and dedupe works. Join mentions to works and group by (researcher, work) to write AUTHORED.
3. Job 2, graph: read pairs, left-join the map once per endpoint and left-join works. Classify each pair with exactly one exclusion reason or none, persisted. Dedupe kept pairs on (low, high, work) and group by (low, high) to build edges. Compute edge IDs with core StableIds.
4. Job 3, metrics: filter AUTHORED to the window. Group by work to get team size, join back, and group by researcher. Join works that reach the maximum team size, degree from the edge endpoints, and conflict-excluded occurrences.
5. Job 4, components: run connected components over researchers that have metrics and the window's edges, then group by component to get sizes.

Shuffle boundaries are at each join and groupBy. The connected-components loop has 2 shuffles per iteration.

METRIC DEFINITIONS AND PARAMETERS (all for window [start, end]; a researcher's works are distinct AUTHORED works whose year falls in the window; n_w is the number of distinct canonical researchers on work w; k = n_w - 1):
- P_r `publicationCount`: number of such works.
- T_r `totalCoauthorOccurrences`: sum of k over those works.
- A_r `averageCoauthorsPerPaper`: T_r / P_r (0 when T_r = 0).
- M_r `maximumCoauthorsOnOnePaper`: maximum k. `maximumCoauthorWorkIds` lists every work reaching it, sorted, including ties.
- C_r `distinctCoauthorCount`: the researcher's degree in the windowed COAUTHORED_WITH graph.
- W_r `weightedDegree`: sum of jointPublicationCount over the researcher's edges.
- `excludedConflictPairOccurrences` is reported alongside, so W_r + excluded = T_r holds and is checked.
- Rows include `identityStatus`. No combined score is computed.

Edges carry `jointPublicationCount` (distinct supporting works), `firstCollaborationYear` and `lastCollaborationYear` (min and max year), `supportingWorkIds` (sorted, distinct), and edgeId = core `coauthorEdgeId(pair, window, policyVersion)`.

Components: componentId is the smallest researcher ID in the component.

Parameters:
- `window` and `policyVersion` come from core `graph.*`.
- `ccMaxIterations` and `shufflePartitions` are required job arguments.
- All four are recorded in params.json and folded into the configFingerprint (sha256 over the core fingerprint plus the parameters).

OUTPUT INVARIANTS (written to invariants.json; all 0 on the fixture): authored-dangling-researcher, authored-dangling-work, pair-accounting (input = kept + excluded), edge-self-loop, edge-non-canonical-order, edge-duplicate-pair, edge-duplicate-id, edge-count-mismatch (size of supportingWorkIds = jointPublicationCount), edge-year-bounds, edge-dangling-endpoint, edge-support-missing-work, metrics-weighted-degree-identity, metrics-bounds, edge-endpoint-without-metrics, component-size-sum, component-edge-split.

STAGE METRICS (shuffle, skew), fixture run:
- 218 stages, 475 tasks.
- Shuffle read 53075 bytes, shuffle write 53075 bytes, largest per-task shuffle read 5234 bytes, 0 bytes spilled.
- Edges are spread over 4 of 4 partitions, 1 to 2 rows each.
- Skew indicators: max team size in window 3, max degree 3, max identity cluster 4, max jointPublicationCount 2.
- Skew handling: the cluster table is broadcast for the map join. Large-team skew and salting are not handled yet; that is open under R-06a-4 and R-06a-5.

OUTPUT PATHS (under `<out>/run=<run-v1-hex>/`, written as Parquet; an existing run directory makes the job fail, so nothing is overwritten):
- `researchers/`, `mention-researcher-map/`, `works/`, `authored/`
- `window=<start>-<end>/coauthor-edges/`, `window=<start>-<end>/excluded-pairs/`, `window=<start>-<end>/researcher-metrics/`, `window=<start>-<end>/components/`
- `manifest.json`, `params.json`, `counts.json`, `invariants.json`

The fixture run's output (temporary) is at C:\Users\figge\AppData\Local\Temp\sc-spark-part-a14750069756277055292\out\run=run-v1-9ce99a2016066f9ca162a2ab21462349b38d0f6948a90552c1642a9d97bedbc3. Logs are in the scratchpad: C:\Users\figge\AppData\Local\Temp\claude\c--Users-figge-OneDrive-Desktop-UIC-Folder-CS-441-CS-441-Scholar-Chain\3abf831a-72c1-4a4a-a7b9-00a178c8334c\scratchpad\sbt-check.log and C:\Users\figge\AppData\Local\Temp\claude\c--Users-figge-OneDrive-Desktop-UIC-Folder-CS-441-CS-441-Scholar-Chain\3abf831a-72c1-4a4a-a7b9-00a178c8334c\scratchpad\spark-test.log.


---

## 2. spark-engineer-repair1-report-wo06a.md

> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `3abf831a-72c1-4a4a-a7b9-00a178c8334c`, subagent transcript `agent-a038f3c101e6fb895`, report delivered 2026-11-02T23:29:28Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE
OWNER: spark-engineer
WORK ORDER: Phase 06a repair-01 (fast track, WO-06a). Repair F1 (broadcast hint on the graph-scale cluster table) and F2 (conflicted clusters are split into singletons). Both were human-decided. Nothing else was changed.

FILES CREATED: none

FILES MODIFIED (all still untracked, all inside modules/spark/**):
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\main\scala\edu\uic\cs441\scholarchain\spark\PartA.scala
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\test\scala\edu\uic\cs441\scholarchain\spark\PartASuite.scala
I did not touch ConnectedComponents.scala, Support.scala, modules/storage/**, ER, or core.

What changed:
- F1: The mention-to-researcher join is now in a new package-private helper, `PartA.attachResearchers(clustered, clusters)`, with no `F.broadcast`, so Spark picks the join strategy itself. A grep of `broadcast(` in modules/spark/src/main now finds nothing. The only other broadcast in the module was this one. I updated the class doc (it used to say "Nothing but single-row aggregates...") to say that no broadcast hint is applied to a graph-scale table.
- F2: The transitive closure of accepted links is now computed as `closureAnchorMentionId`. A closure cluster that contains both members of a mention-scope conflict pair is "conflicted". Every mention in a conflicted cluster gets `anchorMentionId = mentionId`, cluster size 1, and identityStatus `conflicted-split`. Its researcher ID comes from the same `IdUdfs.researcherId(anchorDataset, anchorMentionId)` rule as any other singleton. The old closure anchor is kept in a new nullable column, `conflictedClusterAnchorMentionId`, in both `mention-researcher-map` and `researchers`. The status value `conflicted` is no longer produced. The `conflicted-endpoint` exclusion branch is removed.
- New counts: `conflictedClusters` and `conflictedClusterMentionsSplit`. `researchersConflicted` is renamed to `researchersConflictedSplit`. `params.json` gains a `conflictPolicy` field.
- New invariants: `conflicted-split-not-singleton` (mention-map rows with status conflicted-split and clusterSize != 1, plus researchers with that status and mentionCount != 1) and `conflict-pair-same-researcher` (mention-scope conflict pairs whose two members map to the same researcher, which is ER's rule checked on the output).
- Provenance is unchanged: sourceDataset, sourceRecordId, sourcePipelineRunId, and pipelineRunId are still on every output.

F2 PAIR-HANDLING CHOICE: Pairs with a split endpoint enter the graph, the same way as any other singleton's pairs.
Reasoning: after the split, a split researcher is exactly one mention, and that mention is attributed to its own work. Nothing is merged, so the identity conflict ER found (whether x8 and x10 are the same person) cannot affect the pair. Excluding these pairs would treat a valid singleton differently from every other singleton and would drop real coauthorships.
Consequence: `conflicted-endpoint` is never assigned now. I kept it in the reported reason list, where it is always 0, and kept the `excludedConflictPairOccurrences` metric column, so counts.json and the metric schema stay stable. A grep shows nothing outside modules/spark reads either one. The invariant W_r + excludedConflictPairOccurrences = T_r still holds, with the second term at 0.
A side effect: if two members of a conflicted cluster coauthored the same work, they now get an edge between them instead of a self-pair exclusion. That is consistent with how two distinct singletons are handled.

COMMANDS RUN:
1. `sbt -batch "spark/testOnly ..."`: wrong project name, so the command did not run.
2. The same command piped through grep: blocked by guard-dangerous (the grep text matched the sbt `set` rule), so it did not run.
3. `sbt -batch "sparkAnalytics/testOnly edu.uic.cs441.scholarchain.spark.PartASuite"`: exit 0, `Passed: Total 3, Failed 0, Errors 0, Passed 3`.
4. Negative control for F1: I temporarily put `F.broadcast(...)` back in `attachResearchers` and ran `sparkAnalytics/testOnly ... -- *F1*`. Exit 1: `==> X ... F1: the mention-to-researcher join carries no broadcast hint ... FailException: PartASuite.scala:306` and `Failed: Total 1, Failed 1`. I then removed the hint again.
5. `sbt -batch check` (first run): exit 1. The scalafmt check failed on PartA.scala and PartASuite.scala ("1 files must be formatted", Compile and Test). The format hook had not formatted them.
6. `sbt -batch sparkAnalytics/scalafmt sparkAnalytics/Test/scalafmt`: "Reformatted 1 Scala sources" twice. This touched only the spark module. `git status` showed the same four untracked directories as before.
7. `sbt -batch check` (second run, in the background): exit 0. I grepped the log in a separate command afterwards.

TEST RESULTS (exact lines from the second `sbt check`):
```
[info] Passed: Total 19, Failed 0, Errors 0, Passed 19
[info] Passed: Total 145, Failed 0, Errors 0, Passed 145
[info] Passed: Total 42, Failed 0, Errors 0, Passed 40, Skipped 2
[info] Passed: Total 35, Failed 0, Errors 0, Passed 35
[info] Passed: Total 66, Failed 0, Errors 0, Passed 66
[info] Passed: Total 3, Failed 0, Errors 0, Passed 3
[info] markTestRun: updated C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\.claude\.last-test-run
[success] Total time: 153 s (0:02:33.0), completed Nov 2, 2026, 5:28:07 PM
```
The log had no `[error]` lines. PartASuite: "0 failed, 0 ignored, 3 total".

VALIDATION RESULTS: In the fixture run every invariant is 0, including the two new ones. The test checks that both new invariant names are reported.

Fixture counts, old (before the repair) and new:

| Count | Old | New |
|---|---|---|
| researchers | 12 (X merged as one, status conflicted) | 14 (X8, X9, X10 split) |
| researchersMerged | 4 | 4 |
| researchersConflicted, renamed researchersConflictedSplit | 1 | 3 |
| conflictedClusters (new) | n/a | 1 |
| conflictedClusterMentionsSplit (new) | n/a | 3 |
| maxIdentityClusterSize | 4 | 4 |
| authored | 18 | 18 (X's three mentions were on three different works, so there was no collapse) |
| authoredCollapsedMentions | 1 | 1 |
| inputPairRows | 13 | 13 |
| pairsKept | 7 | 8 (b8-x8 is now kept) |
| pairsCollapsedSameWorkDuplicate | 1 | 1 |

Excluded pairs by reason:

| Reason | Old | New |
|---|---|---|
| unresolved-endpoint | 1 | 1 |
| missing-work | 1 | 1 |
| missing-year | 1 | 1 |
| out-of-window | 1 | 1 |
| self-pair | 1 | 1 |
| conflicted-endpoint | 1 | 0 |

Graph and components:

| Count | Old | New |
|---|---|---|
| coauthorEdges | 5 | 6 (new edge B-X8: w08, 2021, jpc 1) |
| maxJointPublicationCount | 2 | 2 |
| researchersWithMetrics | 8 | 10 |
| maxDistinctCoauthorCount | 3 | 3 (now also asserted) |
| components | 4 | 5 |
| largestComponentSize | 4 | 5 ({A,B,C,D3,X8}) |
| singletonResearchers | 2 | 3 (G, X9, X10) |
| largestComponentFraction | 4/8 = 0.5 | 5/10 = 0.5 |

Changed metrics (P, C, T, A, M, W, M-works):
- B: old 3,2,4,4/3,2,3,[w01] with 1 excluded. New 3,3,4,4/3,2,4,[w01] with 0 excluded.
- X: old 3,0,1,1/3,1,0,[w08] with 1 excluded. Now three researchers:
  - X8: 1,1,1,1.0,1,1,[w08]
  - X9: 1,0,0,0,0,0,[w09]
  - X10: 1,0,0,0,0,0,[w10]
- A, C, D3, E, F, and G are unchanged.
- excludedConflictPairOccurrences is 0 for every researcher (asserted).

Tests added for law 2:
- F1: a new test builds the join with `spark.sql.autoBroadcastJoinThreshold=-1` and asserts that neither the optimized plan nor the executed plan contains "broadcast". I saw it fail with the hint (command 4 above).
- F2: the main test now asserts the following for x8, x9, and x10:
  - each maps to `IdUdfs.researcherId("dblp", m-x*)`, with status conflicted-split, clusterSize 1, and conflictedClusterAnchorMentionId m-x10
  - each X researcher has exactly one AUTHORED row, holding only its own mention
  - exactly 3 mention-map rows carry a conflicted anchor
  I did not run these assertions against the old code. That would have meant reverting all of F2. By construction they fail under the old merge, because x8 and x9 mapped to rid(m-x10), X had three AUTHORED rows, and the new column did not exist.

ASSUMPTIONS:
- A conflicted cluster means a closure cluster that contains both members of at least one mention-scope `conflict.jsonl` record whose two members are both known mentions. Conflict records with an unknown member are ignored, as before.
- The whole closure cluster is split, not just the conflict edge, as the human decided.
- No downstream module reads `researchersConflicted`, identityStatus `conflicted`, or `conflicted-endpoint` (a grep across the repository found matches only in modules/spark).

RISKS:
- New, granularity: splitting the whole cluster also un-merges members that ER accepted with no conflict (for example x9 here). This trades recall for safety, and on real data it raises the researcher count and lowers degree concentration. The `conflictedClusterMentionsSplit` count makes the size of this visible. A finer policy (cutting only the links on conflict paths) would be an algorithm choice for the human.
- Changed: `conflicted-endpoint` and `excludedConflictPairOccurrences` are now structurally 0. They are kept only for schema stability. The human may prefer to remove them in a later phase.
- Changed: the F1 join is now a shuffle join on anchorMentionId. Skew is bounded by the largest identity cluster, which is reported as `maxIdentityClusterSize`, but no salting is applied. A very large merged cluster would concentrate rows in one task.
- Open from before: listener-based stage metrics are asynchronous and may miss the last events.

MANUAL ACTION REQUIRED: none. The repaired files are still untracked. The human commits them once the phase is accepted.
BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: none
NEXT GATE: code-reviewer re-review of F1 and F2 in PartA.scala and PartASuite.scala, then the human gate for WO-06a.

JOB DAG: unchanged except in job 1. The identity CC is now followed by these steps: closure, then the conflicted-cluster join (two joins against the closure), then the re-anchor (left join plus withColumn), then sizes (groupBy anchor), then clusters, then `attachResearchers` (shuffle join, no hint), then mentionMap. `clustered` is now persisted and unpersisted at the end. Jobs 2 to 4 are unchanged, except that the `conflicted-endpoint` branch is gone and the identityStatus columns are no longer joined into pair classification.

METRIC DEFINITIONS AND PARAMETERS: unchanged. The window and policy come from the core config, and ccMaxIterations and shufflePartitions are job arguments, all recorded in params.json. params.json adds `conflictPolicy` as metadata. It is not folded into the config fingerprint, because it is code behavior and is covered by codeVersion.

OUTPUT INVARIANTS: all previous invariants, plus `conflicted-split-not-singleton` and `conflict-pair-same-researcher`. All were 0 on the fixture.

STAGE METRICS (shuffle, skew): I did no local sample run beyond the unit fixture (local[2], 4 shuffle partitions). The fixture's stage counters are not asserted, and I did not record them separately. F1 replaces one broadcast exchange with a shuffle exchange on anchorMentionId.

OUTPUT PATHS (layout unchanged): `<out>/run=<run-v1-hex>/{researchers, mention-researcher-map, works, authored}`, plus `window=<start>-<end>/{coauthor-edges, excluded-pairs, researcher-metrics, components}`, plus manifest.json, params.json, counts.json, and invariants.json. `researchers` and `mention-researcher-map` each gain the nullable column `conflictedClusterAnchorMentionId`.

Logs (scratchpad):
- C:\Users\figge\AppData\Local\Temp\claude\c--Users-figge-OneDrive-Desktop-UIC-Folder-CS-441-CS-441-Scholar-Chain\3abf831a-72c1-4a4a-a7b9-00a178c8334c\scratchpad\sbt-check2.log (green check)
- C:\Users\figge\AppData\Local\Temp\claude\c--Users-figge-OneDrive-Desktop-UIC-Folder-CS-441-CS-441-Scholar-Chain\3abf831a-72c1-4a4a-a7b9-00a178c8334c\scratchpad\sbt-check.log (first check, failed scalafmt)
- C:\Users\figge\AppData\Local\Temp\claude\c--Users-figge-OneDrive-Desktop-UIC-Folder-CS-441-CS-441-Scholar-Chain\3abf831a-72c1-4a4a-a7b9-00a178c8334c\scratchpad\spark-f1-neg.log (F1 negative control)


---

## 3. spark-engineer-report-wo06b.md

> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `3abf831a-72c1-4a4a-a7b9-00a178c8334c`, subagent transcript `agent-a86c2452900cbccaa`, report delivered 2026-11-04T03:19:41Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE

Part B is implemented and `sbt check` passed (exit 0). All six requested jobs (5, 6, 7, 8, 10, 11) are in; nothing was cut. One limit: the only Spark run is the local test fixture. No standalone `PartBMain` sample run was done, and there is no EMR run (deferred by the work order).

OWNER: spark-engineer

WORK ORDER: Phase 06b fast track (WO-06b), Part B on top of committed Part A (ab8c769), HEAD 8843d16.

FILES CREATED:
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\main\scala\edu\uic\cs441\scholarchain\spark\GraphAlgorithms.scala (`Checkpointing`, `Adjacency`, `LabelPropagation`, `KCore`, `BoundedBfs`, `Bridges`)
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\main\scala\edu\uic\cs441\scholarchain\spark\PartB.scala (`PartBParams`, `PartBResult`, `PartB.run`, `PartBMain`)
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\test\scala\edu\uic\cs441\scholarchain\spark\PartBSuite.scala

FILES MODIFIED:
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\main\scala\edu\uic\cs441\scholarchain\spark\ConnectedComponents.scala: now uses `Checkpointing.cut` and `Adjacency.of` (R-06a-4).
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\main\scala\edu\uic\cs441\scholarchain\spark\Support.scala: added `JobFiles.readText` (small report files only).
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\spark\src\test\scala\edu\uic\cs441\scholarchain\spark\PartASuite.scala: `fixture`, `uri` and `rid` changed from `private` to `private[spark]` so PartBSuite can reuse the same fixture. No assertions changed.

COMMANDS RUN:
- `sbt -batch "sparkAnalytics/scalafmt; sparkAnalytics/compile"`: success.
- `sbt -batch "sparkAnalytics/scalafmt; sparkAnalytics/Test/scalafmt; sparkAnalytics/testOnly ...PartBSuite"`: exit 1. The test file failed to compile because the `Validators.given` import was missing. Fixed.
- `sbt -batch "sparkAnalytics/Test/scalafmt; sparkAnalytics/testOnly ...PartBSuite"`: exit 1, "Failed: Total 6, Failed 1, Errors 0, Passed 5". The integration test passed every assertion up to the deliberate tamper step, then hit a Hadoop local-filesystem `ChecksumException` on the rewritten Part A `invariants.json` (a stale `.crc` sidecar file). Fixed by deleting the sidecar in the test.
- `sbt -batch fmt`: exit 0.
- `sbt -batch check`: exit 0. Log is at C:\Users\figge\AppData\Local\Temp\claude\1f54427403e3b6f5\3abf831a-72c1-4a4a-a7b9-00a178c8334c\scratchpad\check.log

TEST RESULTS (exact `sbt check` lines):
```
[info] Passed: Total 19, Failed 0, Errors 0, Passed 19
[info] Passed: Total 61, Failed 0, Errors 0, Passed 59, Skipped 2
[info] Passed: Total 160, Failed 0, Errors 0, Passed 160
[info] Passed: Total 17, Failed 0, Errors 0, Passed 17
[info] Passed: Total 66, Failed 0, Errors 0, Passed 66
[info] Passed: Total 9, Failed 0, Errors 0, Passed 9
[info] Passed: Total 35, Failed 0, Errors 0, Passed 35
[info] markTestRun: updated ...\.claude\.last-test-run
[success] Total time: 302 s (0:05:02.0), completed Nov 3, 2026, 9:17:59 PM
```
The Spark line is the 9: "PartASuite finished: 0 failed, 0 ignored, 3 total" and "PartBSuite finished: 0 failed, 0 ignored, 6 total".

PartBSuite has 6 tests:
1. Checkpoint mode is "reliable" when a checkpoint directory is set.
2. Label propagation on known graphs: empty, two triangles joined by a bridge, path at 2 iterations (not converged) and at 10, star, K4, a two-vertex pair (no oscillation), disconnected with an isolated vertex, and the `algorithmVersion` string.
3. K-core on known graphs: empty, two triangles plus an isolated vertex, path, star, K4 with a pendant, and fail-closed when the round limit is too low.
4. BFS: exact hops, depth limit 4 versus 3, an unreachable pair, the smallest-ID predecessor tie-break, and several pairs at once.
5. Bridges on two bridged triangles plus an isolated member.
6. The full fixture integration (Part A then Part B), described below.

Law 2 holds: every Part B test calls code that did not exist before this phase.

VALIDATION RESULTS: In the fixture run, all 15 Part B invariants and all 18 Part A invariants are 0. Every manifest has `"invariantStatus": "pass"`. The tamper test confirms that a failing Part A invariant appears in every manifest as `"invariantStatus": "fail"`, with `"part-a:edge-self-loop": 1` listed under `invariantFailures`.

JOB DAG (Part B):
1. Read the Part A run directory: `researchers`, `works`, `authored`, `window=<w>/{coauthor-edges, researcher-metrics, components}`, plus `params.json`, which must match the configured window and policy or the run fails, and `invariants.json`.
2. Compute the run ID from the Part A directory listing fingerprint, the Part B config fingerprint and the attempt number. An existing run directory fails the run.
3. Job 6: label propagation over the metric vertices and edges. Group by label, compute the community ID from the member set, then build the membership table, internal and cross-community edge counts, and the cross-community edges table.
4. Job 7: bridges, from the membership and edges.
5. Job 8: k-core peeling.
6. Build researcher graph metrics: membership, bridges, coreness, component and weighted degree. From these, build core `ResearcherMetrics`.
7. Export core-shaped researchers, works and coauthor edges, plus the supporting-works pointer table.
8. Job 5: benchmark pairs are joined to components and classified. Bounded BFS runs on the valid pairs. Hops are joined to edges, giving `paths` and `path-evidence`.
9. Job 10: summary-input tables, built from metrics, coauthor incidences, top works by window, community names and path names.
10. Job 11: count the rows of each written table by reading it back, add the export count invariants, then write `manifest.json`, `params.json`, `counts.json`, `invariants.json`, and the four target manifests.

The driver only collects single-row aggregates, the coreness histogram (one row per coreness value), the top 10 community sizes, at most 5 path-status rows, and the benchmark pair list it was given. There are no broadcast hints.

METRIC DEFINITIONS AND PARAMETERS:
- **algorithmVersion** is `label-propagation-v1-it<N>-selfvote-minlabel` (the test uses `label-propagation-v1-it10-selfvote-minlabel`). It is synchronous and unweighted. Each vertex takes the label most common in its closed neighbourhood (its neighbours plus itself), and ties go to the smallest label. There is no randomness. The run stops early once an iteration changes nothing, which gives the same result as running all N iterations.
- **Community ID** comes from core `StableIds.communityId(algorithmVersion, window, sortedMemberIds)`, computed from each final member set (R-08x-5). The propagation label is kept only as the `propagationLabel` attribute.
- **Bridge measure**: `crossCommunityDegree` counts neighbours in another community. `distinctCommunitiesTouched` counts distinct communities in the closed neighbourhood, so an isolated researcher has 1.
- **Coreness**: iterative peeling. When a round removes nothing, k jumps to the minimum remaining degree plus 1. The run fails closed after `kcoreMaxRounds` rounds.
- **BFS**: all pairs run at once. Each vertex records the smallest-ID adjacent frontier vertex as its predecessor. At most `maxPathDepth` levels run. Path statuses are `found`, `beyond-depth-limit` (same component), `disconnected`, `endpoint-missing` (no metrics in the window) and `invalid-pair` (source equals target). Path query IDs are local `sha256:` hashes of source, target, window, policy and maxDepth; this is not a core ID kind.
- **Required arguments**: `--lp-iterations`, `--max-path-depth`, `--kcore-max-rounds`, `--shuffle-partitions` and `--path-pairs` (a file of `src,dst` lines). The window and policyVersion come from core config. All of them, plus `checkpointMode`, are recorded in `params.json` and the config fingerprint.

FIXTURE RESULTS (window 2020-2022, it10, maxDepth 2):
- **Communities**: 6, sizes [3, 2, 2, 1, 1, 1]. Largest is 3. The 3 singletons are G, X9 and X10, and {E,F} is one community. Label propagation converged after 2 iterations. There are 2 cross-community edges. The partition matches a direct Scala transcription of the rule (`refLp`). The split of the {A,B,C,D3,X8} component into communities of 3 and 2 depends on the hash order of the researcher IDs.
- **Coreness**: {0: 3 (G, X9, X10), 1: 4 (D3, X8, E, F), 2: 3 (A, B, C)}. Peeling took 5 rounds.
- **Paths**:
  - A to D3: found, depth 2, path A, C, D3.
  - X8 to C: found, depth 2, path X8, B, C.
  - D3 to X8: beyond-depth-limit.
  - E to A: disconnected.
  - G to G: invalid-pair.
  - U to A: endpoint-missing.
  - That is 4 hops in total, each edge with jointPublicationCount 1. BFS ran 2 levels.
- **Bridges**: 3 researchers touch more than one community, and the maximum cross-community degree is 2. Per-researcher values match the reference membership. In the letter-graph test, c and d each have degree 3, cross-community degree 1 and touch 2 communities; the rest have cross-community degree 0 and touch 1.

SUMMARY-INPUT SCHEMAS AND THEIR MAPPING TO RAG'S INPUT CLASSES (Spark exports pointers by ID; rag joins them to the core tables):
- **`researcher-profile-inputs`** (`spark:researcher-profile-input:v1`) maps to `ResearcherProfileInput`:
  - `researcherId` and `displayName` give `researcher`, by joining `export/researchers` (core `CanonicalResearcher`).
  - `window{startYear,endYear}` is `window`.
  - `policyVersion` and `metrics[{metric,value}]` give `metrics`. The array is the same one as in core `ResearcherMetrics` (degree, weighted-degree, component-size, core-number).
  - `coauthorEdgeIds` gives `coauthorEdges`, by joining `export/coauthor-edges` (core `CoauthorEdge`).
  - `representativeWorkIds` (up to 5, newest year first, then by work ID) gives `representativeWorks`, by joining `export/works` (core `WorkRecord`).
  - `names` (map from coauthor ID to displayName) is `names`.
  - `provenance` is `provenance`.
- **`community-profile-inputs`** maps to `CommunityProfileInput`: `communityId`, `algorithmVersion`, `window`, `memberIds` (sorted), `internalEdgeCount` (int), `representativeWorkIds` (works of members), `names` (the first 15 members by ID, matching rag's `MaxMembersListed`) and `provenance`.
- **`path-inputs`** maps to `CollaborationPathInput`: `pairId`, `sourceId`, `targetId`, `window`, `hopEdgeIds` (in order from the source, giving `hops` via the coauthor-edges join), `names` (the nodes on the path) and `provenance`.
- Every summary input carries the window (R-08-4).

EXPORT MANIFEST FORMAT: `export/manifests/{neptune,dynamodb,s3-vectors,s3}.json`. Fields: `manifestVersion` ("spark-export-manifest-v1"), `target`, `runId`, `partARunId`, `windowStartYear`, `windowEndYear`, `policyVersion`, `algorithmVersion`, `schemaVersion`, `invariantStatus` (pass or fail, combining Part A and Part B), `invariantFailures`, and `tables[{name, path, format: "parquet", schema, rowCount}]`. Target membership:
- neptune: researchers, works, coauthor-edges, communities, community-membership.
- dynamodb: coauthor-edges, researcher-metrics, researcher-graph-metrics, components, communities, community-membership, cross-community-edges, edge-supporting-works, paths, path-evidence.
- s3-vectors: the three summary-input tables.
- s3: all 15 tables.

OUTPUT INVARIANTS (new, all 0 on the fixture): community-member-missing, community-size-sum, community-size-members, community-id-duplicate, community-edge-accounting (internal plus cross equals edges), cross-edge-not-edge, bridge-inconsistent, bridge-cross-degree-sum (equals 2 times the cross-community edges), bridge-degree-mismatch (against Part A's distinctCoauthorCount), coreness-exceeds-degree, coreness-missing, path-hop-not-edge, path-chain-broken (hops chain, the first hop starts at the source, the last node is the target, hop count equals depth and is at most maxDepth), export-edge-count, export-metrics-count. Part A invariants are carried as `part-a:*`.

STAGE METRICS (shuffle, skew): `counts.json` records the `stage:*` listener totals, as in Part A. They were not captured for this report, and there are no partition or shuffle write-ups (deferred).

OUTPUT PATHS: `<out>/run=run-v1-<hex>/` containing:
- `export/<table>/graphWindow=<s>-<e>/` for windowed tables.
- `export/researchers/` and `export/works/`.
- `export/manifests/*.json`.
- `manifest.json`, `params.json`, `counts.json` and `invariants.json` (with `partB` and `partA` sections).

The fixture run was at C:\Users\figge\AppData\Local\Temp\sc-spark-part-b7994204585893435950\out-b\run=run-v1-83051101a4acacb0b10dd664f5abdb3b225a38488f66f132113d3c2b6d05f965

The export tables are researchers, works, coauthor-edges, edge-supporting-works, researcher-metrics, researcher-graph-metrics, components, communities, community-membership, cross-community-edges, paths, path-evidence, researcher-profile-inputs, community-profile-inputs and path-inputs. Rows in researchers, works, coauthor-edges and researcher-metrics decode through `Wire.decode` with validation as core `CanonicalResearcher`, `WorkRecord`, `CoauthorEdge` and `ResearcherMetrics` (tested), which settles R-06a-10 / R-07-2. The edge column mapping is jointPublicationCount to coauthoredWorkCount, firstCollaborationYear to firstYear, and lastCollaborationYear to lastYear.

ASSUMPTIONS:
- Part B is a separate run that reads one Part A run directory. Its run ID is derived from the Part A listing, and the Part A run ID is recorded in every manifest.
- Export provenance `pipelineRunId` is the Part B run ID. Researchers and works keep their source dataset and source record ID, and computed elements use `scholarchain-pipeline` with the entity ID.
- Edge `confidence` is 1.0, because edges are a deterministic aggregation of resolved pairs.
- Label propagation and the bridge measure are unweighted.
- R-06a-12: conflicted-endpoint and excludedConflictPairOccurrences are kept at 0 for schema stability (decision: keep).

RISKS:
1. R-06a-4 is partly addressed. Iterations use a reliable checkpoint when a SparkContext checkpoint directory is set (the Part B tests run this way), and otherwise fall back to localCheckpoint (Part A tests run this way). EMR must set a checkpoint directory. Reliable checkpoint files are not cleaned up automatically.
2. R-06a-5: the `edge-supporting-works` pointer table is added, but the inline `supportingWorkIds` stays uncapped because core `CoauthorEdge` requires it.
3. Large communities: `memberIds`, and the joined string used for the community ID, are one row per community. A giant community concentrates memory and skew in one task. Hub vertices skew the label-propagation vote window.
4. BFS work grows with the number of pairs times the reachable vertices. It is intended for small benchmark sets.
5. Rag fields Spark cannot supply as-is: rag's inputs expect full `CoauthorEdge` and `WorkRecord` objects, and Spark exports IDs that need a join. `orcid` is always null, `institutionIds` and `externalIds`/`topicIds` are empty, and there is no abstract. `ResearcherMetrics` holds only degree, weighted-degree, component-size and core-number (no betweenness or pagerank).
6. Edge confidence 1.0 does not propagate ER match confidence.
7. Fixture community sizes depend on the hash order of researcher IDs. The test uses a reference transcription of the rule for that split, plus order-independent facts.
8. Stage metrics, skew and partition write-ups, `PartBMain` and EMR are untested (deferred).

MANUAL ACTION REQUIRED: None for this phase. For EMR runs, the checkpoint directory must be configured (infra-engineer and deploy-engineer) and a path-pairs file supplied.

BLOCKED-ON OWNER: none

BLOCKED-ON EVIDENCE: none

NEXT GATE: code-reviewer review of the spark diff, then test-engineer adversarial tests. After that, storage-engineer consumes the export manifests and core-shaped tables, and rag-engineer adapts to the summary-input pointer tables.
