# Phase 15: local Spark Part A and Part B results (human-run, off-cluster local mode)

Recorded by the orchestrator from the output the human pasted, 2026-11-26. The human ran spark-engineer's instructions (local-spark-spark-engineer.md) with `sbt sparkAnalytics/Test/runMain`, Spark local[4], on Windows 11. These are LOCAL-MODE, OFF-CLUSTER outputs; they do not show Spark running on EMR (EMR blocker: Scala 2.12 runtime, see run-F1-spark-deploy-engineer.md).

Inputs: EMR attempt-5 Hadoop output run-v1-88e830d7...5309 (downloaded); ER decisions run:v1:35c93a61...00ce (manifest sha256:b9ae7943...bc3e); bounded-dev.conf (window 2015-2025, coauthor-policy-v1); code version 793b7eb5ebd9. Both sbt exits: 0.

## Part A

- Run ID run:v1:8dd5584e278d85bac52999463993c42b44271ee229672fa974987543bca8b73c; output file:///C:/Users/figge/scholarchain-er/phase15-A/spark/part-a/run=run-v1-8dd5584e...b73c
- Inputs: author-paper rows 35, pair rows 285, work rows 7; malformed 0.
- ER: accepted 20 (work links not applied 14; mention links 6, applied 1, dangling 5); vetoes rejected 431, unresolved 517, conflict 0; veto mention pairs 948, within closure 0; distinct ER run IDs 1; unparseable or incomplete records 0.
- Identity: researchers 34, merged 1, conflicted split 0, max identity cluster 2.
- Edges: pairs kept 285, excluded 0 (all reasons); coauthorEdges 285; max joint publication count 1; partitions 4 non-empty, rows 69-73 per partition.
- Metrics and components: researchersWithMetrics 33; max team size 24; max distinct coauthors 23; components 4; largest 24; singleton researchers 1; largestComponentFraction 0.7273.
- Stage metrics (local): 269 stages, 602 tasks, shuffle read 456269 B, write 462275 B, max task shuffle read 230505 B, spill 0.
- Invariants: all 24 = 0.

## Part B

- Run ID run:v1:e780f2ff7d0729d0b64a52a1f5686c40f3ff008f82f608c68751f7e9eab1ec07 (partA = the run above).
- Communities 4 (largest 24, singleton 1), cross-community edges 0, LP converged in 2 iterations.
- k-core: 6 rounds; coreness 0: 1 researcher, 2: 8, 23: 24.
- Paths: found 2, disconnected 2, beyond depth 0, endpoint missing 0, invalid 0; path hops 2; BFS levels 2.
- Export rows: researchers 34, works 7, coauthor-edges 285, edge-supporting-works 285, researcher metrics 33, components 33, communities 4, paths 4, path evidence 2.
- Stage metrics (local): 301 stages, 782 tasks, shuffle read 298712 B, write 304037 B, spill 0.
- Invariants: all 15 = 0; invariantStatus pass in the PART-B line and all four export manifests.

## Comparison with spark-engineer's expected values

- Pinned values (BoundedDevConfigSuite no-merge case): all MATCH (coauthorEdges 285; paths found 2, disconnected 2; pathHops 2).
- Derived ER and input counts: all MATCH.
- Derived graph shape (hedged, not observed by the agent): researchers 34 matches; DIFFERENCES: researchersWithMetrics 33 (expected 32), components 4 (expected 3), singletonResearchers 1 (expected 0), largestComponentFraction 0.727 (expected 0.75 = 24/32). Consistent with one researcher who has metrics but no coauthor edge (coreness 0 count 1; singleton community 1). Reported as observed; routed to the Phase 16 graph-correctness check, not adjusted.
