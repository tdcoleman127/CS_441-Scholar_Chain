# Phase 16 review round 2: code-reviewer (closing review, 27cea7c..b6c1072; independent label review)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-29 (UTC).

VERDICT: APPROVE (3 MINOR, non-blocking). Independence gate for G3 labels met: reviewer agrees with all 12.

Observed by the reviewer: `sbt -batch 'rag/testOnly *RetrievalBenchmarkSuite *RankingMetricsSuite'`:
`Passed: Total 13, Failed 0, Errors 0`; every RETRIEVAL-RANK and RETRIEVAL-EVAL line identical to
raw/g3-retrieval-benchmark-sbt.txt. Not observed (fence): sha256sum, od.

A. G3 label review (hand-derived from RuntimeFixtures.scala:79-149 and work lines, header rules):
| Q | Rule | Labels in file | Reviewer |
|---|---|---|---|
| G1 | COAUTH bob | alice2 carol2 | agree |
| G2 | COAUTH dave | carol2 erin2 alice1 (alice-dave edge 2010-14) | agree |
| G3 | COAUTH alice | bob2 dave1 | agree |
| G4 | PATH alice,erin (4 hops) | bob2 carol2 dave2 gina1 | agree |
| G5 | PATH bob,dave | carol2 alice1 erin1 | agree |
| G6 | BRIDGE | carol2 dave2 | agree |
| G7 | TOPN 3 (11,10,9; 6th = 3) | dave/erin/carol 2; gina/bob/alice 1 | agree |
| G8 | COMMUNITY erin | dave2 gina2 | agree |
| T1 | "graph neural network" (w01, w02, w10) | alice2 bob2 zhang-2 2 carol1 | agree |
| T2 | "wireless sensor network" (w06, w07) | dave2 erin2 gina2 carol1 | agree |
| T3 | "secure multiparty computation" (w04) | carol2 dave2 bob1 erin1 | agree |
| T4 | "formal verification" (w08) | frank2 hank2 | agree |
deriveLabels (RetrievalBenchmarkSuite.scala:109-155) reads only edges, metrics, graphMetrics and work lines (no
retriever code). RankingMetricsSuite hand values correct (IDCG@3 5.392789; nDCG 0.649015, 0.395144). Only rag
main-source change is eval/RankingMetrics.scala; no retrieval weight, limit or threshold changed. Recomputed
graph recall@10 4.75/12 = 0.3958 and vector precision@1 11/12.

B. G4: B01-B13 match RuntimeFixtures; LocalFixture.scala:79-96 checked against the capture; B06/B10/B12 differences
real and stated honestly; rating means verified.
C. docs/evaluation.md: 30+ numbers traced to cited files across G1-G7, all correct; facts vs interpretation separated;
negative results, NOT RUN items, single rater n=10, fixture-only status stated.
D. Process: step 2 PART lines match 4/1/2/1, kcoreRounds 44, max coreness 12; run-bounded-pipeline.sh change is
comment-only and resolves the review-16 MINOR; answer-capture.sh writes the key to a mode-600 header file via printf
and unsets it (command.log "api_key=(set, not printed)"); requests sequential ~2 s apart (under 2 rps); rating editor
CSP default-src 'none', no fetch/XHR/remote src; sealed capture SHA256SUMS unchanged by b281cdf; ownership respected;
no account ID (only the 123456789012 self-test dummy).

Findings (MINOR):
1. docs/evaluation.md:270-276 (and step5 report line 20): B03 also differs from the expected column (expected
   "abstain: no path within depth 4"; response "disconnected", Gina in a separate LocalFixture component): 4
   differences, not 3. Owner: documentation-engineer.
2. docs/evaluation.md:282-284: "abstention text drives the low clarity" exceeds the evidence (B12 uses the same format
   and was rated clarity 4; n=4). At most a weak hint. Owner: documentation-engineer.
3. load-tests/answer-capture.sh:33 vs 236-237: `redacted` is also set when the headers file changes (sed strips CR on
   Git Bash), so all 10 rows say redacted=yes although no body was redacted; "raw" headers are not byte-raw.
   Owner: experiment-engineer. Deferred to the Phase 17 first pass (sealed run unchanged; note in results).
Repairs (closing change set): findings 1-2 fixed by documentation-engineer in docs/evaluation.md (4 differing cases
B03/B06/B10/B12; clarity inference softened to a weak hint); G3 and G4 wording cites this review; README D16 updated;
agent observed `LINKCHECK links=156 broken=0`. Narrow text fixes; no re-review round.
Also: ratings CSV sha256 not yet in raw/SHA256SUMS (experiment-engineer, Phase 17 first pass); spark-part-b records
label input_set=sample-v1 for the real-data run (pre-existing, out of scope).
