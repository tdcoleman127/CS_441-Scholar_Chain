# Phase 16 step 1: real-data path pairs: spark-engineer report (condensed)

Assembled by the orchestrator from spark-engineer's reports, 2026-11-28 (UTC). Work order: prompt.md step 0.

```text
STATUS: COMPLETE (after two human actions; no commit by the agent)
Pass 1 BLOCKED-ON human: needed real Part A tables locally. Format found: PartB.parsePathPairs (PartB.scala:86),
one `src,dst` per line, # and blank lines skipped, malformed lines skipped silently; status rules PartB.scala:582-588;
maxPathDepth=4 (run-bounded-pipeline.sh:169). Old file bounded-dev-path-pairs.txt was hand-derived from the sample XML.
Human action 1: read-only download of part-a run 85b2b088 window=2015-2025 components/ and coauthor-edges/ plus
manifest.json to C:/Users/figge/scholarchain-p16/parta (scholarchain-readonly denied kms:Decrypt by design;
downloaded with scholarchain-admin).
Pass 2 BLOCKED-ON human: guard blocks `sbt runMain` for agents; no local parquet reader. Created
PathPairSelection.scala (select/render/parseExpectations, PathPairSelectionMain) and PathPairSelectionSuite.scala
(8 known-graph tests incl. cross-check against PartB BoundedBfs and status rule; 2 file-pin tests ignored until the
file existed). sbt check exit 0 (after sbt fmt).
Human action 2: ran PathPairSelectionMain (Test/runMain, local[2]) on the downloaded data:
  PAIR-SELECT partA=run:v1:85b2b088...47aa window=2015-2025 rule=path-pair-selection-v1 maxDepth=4
  researchers=23150 edges=36594 components=5209 top4=7948/49/34/32
  found depth 1,2,3,4; beyond-depth-limit 1; disconnected 2; negative-control endpoint-missing; unavailable=(none)
  wrote real-10k-path-pairs-v1.txt (8 pairs)
Pass 3: copied byte for byte to modules/spark/conf/real-10k-path-pairs-v1.txt
  sha256 7c5e0daad55c671bebe97b4f1c58b7f64b9cf2eafbfe764fe3dab6c56b5a0724; 8 data lines, LF, no account ID, no s3://.
  Removed both .ignore tags. sbt check exit 0: spark "Passed: Total 60, Failed 0, Errors 0, Passed 60";
  PathPairSelectionSuite 10 total, 0 failed, 0 ignored; other modules Failed 0, Errors 0; markTestRun updated
  (orchestrator observed the marker refreshed at 16:43:29 local).
Expected EMR Part B result: found 4, beyond-depth 1, disconnected 2, endpoint-missing 1.
Upload (human, after commit): artifacts/spark-conf/<commit>/real-10k-path-pairs-v1.txt with scholarchain-admin.
```

Orchestrator note: the change touches modules/spark/**, so under the jar-revision rule (run-bounded-pipeline.sh:67-69)
the ce6209f jars no longer qualify; the human rebuilds (package.sh --skip-image) and uploads jars for the new commit
before the Part B rerun. Gate before the run: code-reviewer.
