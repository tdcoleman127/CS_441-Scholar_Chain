# Phase 16 review round 1: code-reviewer (path-pair selector, uncommitted at 27cea7c)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-28 (UTC).

VERDICT: APPROVE (2 MINOR; deferred to the Phase 16 closing pass, so the jars are rebuilt only once and no
further modules/ change lands before the Part B rerun)

Scope: PathPairSelection.scala, PathPairSelectionSuite.scala, modules/spark/conf/real-10k-path-pairs-v1.txt.

- Check 1: deterministic (no seed; size desc then componentId asc, then min aggregates); unavailable categories listed,
  never forced (PathPairSelection.scala:118, :126, :139, :149).
- Check 2: file parses with PartB.parsePathPairs (all header lines start with #); expected statuses follow
  PartB:583-588 using the same components and coauthor-edges tables (PartB:237-241), same Adjacency, BFS depth equals
  single-source distance, maxPathDepth=4.
- Check 4: header has run ID, window, dataset, counts; no s3://, no 12-digit number; negative control equals the first
  source of bounded-dev-path-pairs.txt.
- Check 5: imports core, Spark, ujson only; PartB unchanged; only top-4 rows and single minimums reach the driver.
- Check 6: all paths under modules/spark/**.

Findings (MINOR, owner spark-engineer):
1. PathPairSelectionSuite.scala:224-276: the file-pin test checks shape, not the pair IDs or a hash (changing one
   target ID keeps all 10 tests green). Pin the 8 lines or the sha256. The cross-check (:100-106) re-implements
   PartB's status rule instead of calling it.
2. PathPairSelection.scala:190-191, :197-198: render() hardcodes "equal to SPARK_MAX_PATH_DEPTH" and the
   "Zoe Ibanez sample endpoint" text whatever the inputs. The committed file is correct (tests :259-262, :278-290).

Risk noted: PartB does not check the header's Part A run ID against --part-a; the Part B rerun must use
run=run-v1-85b2b088... (deploy-engineer gate).
Not observed (fence): sbt (owner: spark Passed 60, Failed 0); sha256sum (owner: 7c5e0daa...0724).
