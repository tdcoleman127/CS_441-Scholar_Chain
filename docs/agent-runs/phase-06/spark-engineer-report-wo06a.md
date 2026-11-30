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
