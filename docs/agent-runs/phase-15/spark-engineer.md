# Phase 15: spark-engineer report (condensed)

Assembled by the orchestrator from spark-engineer's final report, 2026-11-25. The first attempt stopped on an API usage limit before writing any file; this is the resumed run. No runMain, no commit.

```text
STATUS: COMPLETE (with one human decision: the approved window 2015-2020 gives an empty windowed graph on
the committed samples)
OWNER: spark-engineer

FILES CREATED: modules/spark/conf/bounded-dev.conf; modules/spark/conf/bounded-dev-path-pairs.txt (4 pairs);
modules/spark/src/test/scala/.../BoundedDevConfigSuite.scala (9 tests)
FILES MODIFIED: modules/spark/src/main/scala/.../PartB.scala: PartBMain's inline pairs parsing moved,
unchanged, into PartB.parsePathPairs(text) so tests use the real reader. Behaviour unchanged.

COMMANDS: sparkAnalytics/testOnly BoundedDevConfigSuite with a placeholder pairs file (exit 1, 2 expected
failures: computed IDs printed, and the no-secrets test matched a comment word); sparkAnalytics/test exit 0
(49 passed); sbt check exit 1 (scalafmt on the new suite); sparkAnalytics/Test/scalafmt; sbt check rerun
exit 0 in 334 s, markTestRun updated.
TEST RESULTS (sbt check): 769 tests, 0 failed, 0 errors, 2 skipped (task totals 80, 160, 73 with 2 skipped,
63, 70, 191, 83, 49).

CONFIG (scholarchain.*): config-schema-version 1; entity-resolution policy er-policy-v5, auto-match 0.85,
review 0.55; graph window 2015-2020, policy coauthor-policy-v1; bridges label-propagation-v1-synthetic,
max-iterations 10, min-edge-weight 1.0. Infrastructure keys stay core-reference placeholders (Part A and B
never check placeholderProblems; test 2 pins the list).
PAIRS: endpoint IDs computed from the committed DBLP sample with the same ID functions Hadoop and Part A use
(Zoe Ibanez to Lucja Probka; Soren Prove to Nguyen Thi Mau; Zoe to Soren; Soren to Josiah Carberry, which
depends on ER merging Ada Sample 0001's mentions). Absent endpoints give status endpoint-missing.

MAIN FINDING (human decision): every DBLP sample work is from 2023, 2024, 2025 or has no year. Under the
approved window 2015-2020, Part A on the samples yields 0 coauthor edges, 0 metrics rows, 0 components, and
Part B returns all 4 pairs endpoint-missing. Options: a window covering 2023-2025 (no longer matching
runtime_algorithm_env) or an input tier with in-window years.

MANUAL ACTION: decide the window; upload both files (suggested artifacts/spark-conf/<sha>/...) and export
SCHOLARCHAIN_SPARK_CONFIG_URI (must end in .conf) and SCHOLARCHAIN_SPARK_PATH_PAIRS_URI; commit; run
ResolveMain. infra-engineer to confirm the EMR instance role can read that location.
```
