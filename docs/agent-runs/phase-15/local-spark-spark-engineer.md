# Phase 15: local Spark Part A and Part B instructions (spark-engineer, condensed)

Assembled by the orchestrator from spark-engineer's final report, 2026-11-26 (UTC). Read-only work order: no files written by the agent, no build change. Human decision: Spark runs off-cluster in local mode because EMR 7.14's Spark is built for Scala 2.12 (F1 evidence).

## Findings

- `Compile` has no Spark on the run classpath and does not fork; the `Test` configuration has Spark 3.5.8 (_2.13) and Hadoop client on its classpath, forks, and passes the 16 JDK 17 `--add-opens` flags. So use `sparkAnalytics/Test/runMain` (observed via `sbt show`).
- Both mains build `SparkSession` without a master; pass `-Dspark.master=local[4]` (plus `spark.driver.host=127.0.0.1`, `spark.ui.enabled=false`) for the session with sbt `set` (build.sbt unchanged).
- Windows: HADOOP_HOME=C:\hadoop with winutils.exe and hadoop.dll on PATH (observed); use `file:///C:/...` URIs for Hadoop paths and a plain path for `--config`.
- Argument mapping (run-bounded-pipeline.sh lines 688-698, 706-716): `--authorpapers <hadoop>/team-extract/authorpapers`, `--pairs <hadoop>/team-extract/pairs`, `--works <hadoop>/dblp-extract/works`, `--er <decisions dir>`; Part A `--cc-max-iterations 20 --shuffle-partitions 4`; Part B `--lp-iterations 10 --max-path-depth 4 --kcore-max-rounds 20 --shuffle-partitions 4 --path-pairs <file URI>`; `--code-version 793b7eb5ebd9` (no module, build, or project change since the EMR jar commit).
- The earlier "285 coauthor edges" was BoundedDevConfigSuite on synthetic test inputs, not real inputs; its no-merge case matches the real ER decisions, so its pinned values are the expected values.

## Commands (Git Bash, fresh window)

```bash
# 0. Setup and preflight
REPO="/c/Users/figge/OneDrive/Desktop/UIC Folder/CS 441/CS_441-Scholar_Chain"
ER=C:/Users/figge/scholarchain-er/phase15-A
U="file:///$ER"
CV=793b7eb5ebd9
env | grep '^SCHOLARCHAIN_'                      # MUST print nothing; else:
unset $(env | grep -o '^SCHOLARCHAIN_[A-Z_]*')
ls /c/hadoop/bin                                  # winutils.exe hadoop.dll

# 1. Download the Hadoop run (attempt 5)
ACCT=$(aws sts get-caller-identity --profile scholarchain-admin --query Account --output text)
HRUN=run-v1-88e830d78b4e0ed8f276a8e0af6554a0efe2a1f81a28c4f861367c74b6525309
aws s3 cp --recursive "s3://scholarchain-dev-curated-$ACCT/bounded-smoke/hadoop/env=dev/run=$HRUN/snapshot=sample-manifest-v1/" "$ER/hadoop/" --profile scholarchain-admin
find "$ER/hadoop" -type f | wc -l                                # expect 65
cat "$ER"/hadoop/team-extract/authorpapers/part-* | wc -l        # expect 35
cat "$ER"/hadoop/team-extract/pairs/part-* | wc -l               # expect 285
cat "$ER"/hadoop/dblp-extract/works/part-* | wc -l               # expect 7

# 2. Copy the config files to a path without spaces
mkdir -p "$ER/conf" "$ER/spark"
cp "$REPO/modules/spark/conf/bounded-dev.conf" "$REPO/modules/spark/conf/bounded-dev-path-pairs.txt" "$ER/conf/"
sha256sum "$REPO"/modules/spark/conf/* "$ER"/conf/*              # copies must match the originals

# 3. Part A
cd "$REPO"
MSYS_NO_PATHCONV=1 sbt -batch -no-colors \
  'set sparkAnalytics / Test / javaOptions ++= Seq("-Dspark.master=local[4]", "-Dspark.driver.host=127.0.0.1", "-Dspark.ui.enabled=false")' \
  "sparkAnalytics/Test/runMain edu.uic.cs441.scholarchain.spark.PartAMain --config $ER/conf/bounded-dev.conf --authorpapers $U/hadoop/team-extract/authorpapers --pairs $U/hadoop/team-extract/pairs --works $U/hadoop/dblp-extract/works --er $U/decisions --out $U/spark/part-a --cc-max-iterations 20 --shuffle-partitions 4 --code-version $CV" \
  2>&1 | tee "$ER/spark/part-a.log"; echo "sbt exit ${PIPESTATUS[0]}"

# 4. Part B (PARTA must equal the output= value in the PART-A line)
grep 'PART-A run=' "$ER/spark/part-a.log"
PARTA="$U/spark/part-a/$(ls "$ER/spark/part-a")"; echo "$PARTA"
MSYS_NO_PATHCONV=1 sbt -batch -no-colors \
  'set sparkAnalytics / Test / javaOptions ++= Seq("-Dspark.master=local[4]", "-Dspark.driver.host=127.0.0.1", "-Dspark.ui.enabled=false")' \
  "sparkAnalytics/Test/runMain edu.uic.cs441.scholarchain.spark.PartBMain --config $ER/conf/bounded-dev.conf --part-a $PARTA --out $U/spark/part-b --lp-iterations 10 --max-path-depth 4 --kcore-max-rounds 20 --shuffle-partitions 4 --path-pairs $U/conf/bounded-dev-path-pairs.txt --code-version $CV" \
  2>&1 | tee "$ER/spark/part-b.log"; echo "sbt exit ${PIPESTATUS[0]}"

# 5. Collect results
grep -h 'PART-' "$ER"/spark/part-*.log
cat "$ER"/spark/part-a/run=*/invariants.json "$ER"/spark/part-a/run=*/counts.json "$ER"/spark/part-a/run=*/params.json
cat "$ER"/spark/part-b/run=*/invariants.json "$ER"/spark/part-b/run=*/counts.json
grep -h invariantStatus "$ER"/spark/part-b/run=*/export/manifests/*.json
cd "$REPO" && git status --short                 # expect nothing new
```

Notes: Spark logs to stderr, so sbt may prefix lines with `[error]`, and Windows may print "Failed to delete temp dir" on exit; both are harmless. Judge success by the exit code, the PART lines, and invariants.json. Both mains refuse an existing `run=` directory; a rerun needs `--attempt 2` or a new `--out`. Fallback if quoting fails: run `sbt` (shell) and type the `set ...` and `sparkAnalytics/Test/runMain ...` lines with the values written out.

## Expected results

- Exit codes 0 (2 = bad arguments or config; 3 = invariant failure). Part A invariants.json all 0; Part B invariantStatus `pass` in the PART-B line and all four manifests.
- Part A params.json: window 2015-2025, coauthor-policy-v1, ccMaxIterations 20, shufflePartitions 4, erDecisions.pipelineRunId run:v1:35c93a61...00ce, er-policy-v5, manifestSha256 sha256:b9ae79432f581b4350319298a6ad615a545fcdbe6830a4895897e297d839bc3e.
- Pinned (BoundedDevConfigSuite no-merge case): coauthorEdges 285; path pairs 1 and 2 found at depth 1, pairs 3 and 4 disconnected (ER did not merge Ada Sample 0001); paths found 2, disconnected 2, others 0.
- Derived (not observed): erAcceptedRecords 20, erAcceptedWorkLinksNotApplied 14, erAcceptedMentionLinks 6 (applied 1, Carberry; dangling 5); vetoes rejected 431, unresolved 517, conflict 0; inputs 35 / 285 / 7; researchers 34, with metrics 32, components 3 (24, 5, 3), largest fraction 0.75. Known skew: SampleP25 has 24 authors and produces 276 of the 285 pairs.
- Report any difference as is; do not fix it up. These are local-mode, off-cluster outputs and must be labelled that way; they do not show Spark on EMR.
