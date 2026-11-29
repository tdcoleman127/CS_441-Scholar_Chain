# Phase 16 step 5: docs/evaluation.md: documentation-engineer report (condensed)

Assembled by the orchestrator from documentation-engineer's final report, 2026-11-29 (UTC). HEAD during the work
moved from 2c9c2a2 to b281cdf (ratings CSV moved into experiments/phase-16/eval/).

```text
STATUS: COMPLETE (no commit by the agent)
Created docs/evaluation.md: sections 0-8 (method; groups 1-7 each with Measured / Interpretation / Threats to
validity / Missing data; Reproduction). Modified README.md: deliverable-index row D16 links to docs/evaluation.md.
Replayed:
- derive.py --check: [derive] RESULT status=REPRODUCED files=21
- make-plots.sh --check: [make-plots] RESULT status=REPRODUCED (18 CHECK SAME)
- sha256sum -c eval/raw 8/8 OK; G4 capture run 26/26 OK
- sbt -batch check exit 0: 793 tests, 0 failed, 0 errors, 2 skipped, [success] Total time: 439 s
- validate-agent-files.sh: RESULT: PASS
- not replayed: g7_verify_checksums.sh, cloud runs
Link check (paths and anchors) on docs/evaluation.md and README.md: LINKCHECK links=150 broken=0. No 12-digit number,
no ALB hostname in the doc.
Human ratings (single rater, n=10, eval/g4-human-ratings-v1-filled.csv sha256 38b11c84...2c9f): usefulness mean 3.1
(range 2-4), clarity mean 2.3 (range 1-4). B06, B10, B12 answers differ from the sheet's expected column (service
answers from LocalFixture; expected column from RuntimeFixtures); stated, not scored as errors.
Gaps kept as NOT_MEASURED / not run: supporting-publication validity; per-algorithm breakdown of known-graph tests;
sbt clean check from a clean checkout; OpenSearch (not implemented).
Risks: ratings CSV sha256 not in raw/SHA256SUMS (experiment-engineer); G3 label review record pending; G6 tool
attributes phase-16/review-01 to deploy-engineer (it covers spark-engineer's work; listed as a threat); README line
410 and rows D07, D17 still say docs/evaluation.md PENDING (Phase 17 pass).
```
