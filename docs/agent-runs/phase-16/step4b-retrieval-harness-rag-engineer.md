# Phase 16 step 4b: ranked-retrieval evaluation harness: rag-engineer report (condensed)

Assembled by the orchestrator from rag-engineer's final report, 2026-11-29 (UTC). Offline, fixture mode, at f9106c2.

```text
STATUS: COMPLETE (no commit by the agent; no production behaviour change, git diff --stat HEAD empty)
Created (modules/rag/**):
- src/main/.../rag/eval/RankingMetrics.scala: pure functions ranking-metrics-v1 (Recall@K, Precision@K, MRR@K, graded
  nDCG@K, mean, rankByScore with tie-break by ID); not called by the runtime.
- src/test/.../RankingMetricsSuite.scala: 9 known-answer tests (no relevant items, empty ranking, K > list, ties,
  duplicates, invalid K or grade).
- src/test/.../RetrievalBenchmarkSuite.scala: 4 tests.
- src/test/resources/retrieval-benchmark-v1.txt: 12 questions, graded labels 0-2; header documents labelling rules
  R-COAUTH, R-PATH, R-BRIDGE, R-TOPN, R-COMMUNITY, R-TOPIC.
Checks inside the suite: every label equals the label recomputed from RuntimeFixtures and work lines without retriever
code; graph-only and fused bundle IDs equal GraphRagPipeline.answer(...).audit.bundleId for all 12 questions; rankings
stable on a second pass; 10 profiles ingested.
sbt check exit 0 ("[success] Total time: 544 s"): 793 tests, 0 failures, 0 errors, 2 skipped (780 + 13 new);
12 RETRIEVAL-EVAL lines byte-identical to the standalone run. Orchestrator observed the markTestRun marker refresh
(20:28:12 local).

Metrics, all 12 questions (recall / precision / mrr / ndcg):
| mode   | k=1                     | k=3                     | k=5                     | k=10                    |
| graph  | .2153/.5833/.5833/.5833 | .3958/.3889/.5833/.5383 | .3958/.2333/.5833/.5236 | .3958/.1167/.5833/.5201 |
| vector | .3194/.9167/.9167/.8056 | .6875/.6667/.9583/.7764 | .7917/.4833/.9583/.8058 | .8056/.2500/.9583/.8168 |
| fused  | .2569/.6667/.6667/.6667 | .5347/.5000/.6667/.6445 | .5694/.3333/.6667/.6400 | .5833/.1750/.6667/.6399 |
Subsets: graph-intent (8) fused k=10 recall .8750, nDCG .9599, MRR 1.0 (graph-only recall .5938); topic (4): planner
refuses all (unsupported-intent), graph and fused 0, vector k=10 recall .9375; G8 community: graph ranking empty
(community stage returns only the subject).

Assumptions: unit of retrieval = researcher ID; question subjects removed from rankings; "fused" = the runtime's
existing fusion (graph facts first, then the semantic items kept in the bundle; no score fusion); semantic top-K 10;
no weights, limits or thresholds changed.
Risks: n=12 toy fixtures; fake hashed bag-of-tokens embedder (scholarchain-fake-hashed-bow-v1), not Titan;
SemanticContext.MaxTotalChars caps vector contexts at 6-7 items (K=10 effectively ~7); the same agent wrote labels
and harness, so labels need independent review (code-reviewer) before results are cited; the suite mirrors the
pipeline's private retrieval dispatch (bundle-ID check guards drift).
Next gate: independent label review; experiment-engineer re-runs group 3 and freezes raw results.
```
