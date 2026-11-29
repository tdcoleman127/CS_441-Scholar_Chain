# Phase 16 agent report: index and outcome

Assembled by the orchestrator, 2026-11-29 (UTC). Work order: docs/agent-runs/phase-16/prompt.md. Human decisions:
human-gate.md (human-owned). Runtime stayed in fixture mode.

## Outcome

| Step | Owner | Status | Evidence |
|---|---|---|---|
| 1 Real-data path pairs v1 (8 pairs, deterministic selector) | spark-engineer (+ human data download and selector run) | COMPLETE; review-01 APPROVE (2 minor deferred) | step1-path-pairs-spark-engineer.md; review-01.md |
| 2 spark-part-b rerun on EMR with real pairs | deploy-engineer | COMPLETE after 2 blocked dispatches (wrong bucket in orchestrator instructions; re-upload not landed): paths 4/1/2/1 as expected, all other counts identical to Phase 15 attempt 2, ~USD 0.12 | step2-part-b-real-pairs-deploy-engineer.md; reports/deployments/phase-16/ |
| 3 NAT off + Container Insights off + review-16 comment fix | infra-engineer (+ human apply) | COMPLETE: plan fea2afef (0/5/4) applied (NAT deleted 2026-11-29T01:13:34Z); retry stale; re-plan no changes | step3-nat-off-plan-infra-engineer.md |
| 4 Evaluation suite groups 1-7 | experiment-engineer | COMPLETE: G1, G2, G5, G6, G7 measured; G4 partial; G3 initially NOT_MEASURED | step4-evaluation-experiment-engineer.md; experiments/phase-16/eval/ |
| 4b Ranked-retrieval harness (G3) | rag-engineer | COMPLETE: retrieval-benchmark-v1 (12 questions), graph/vector/fused metrics | step4b-retrieval-harness-rag-engineer.md |
| 4c/4d G3 recorded; rating editor; answer capture | experiment-engineer (+ human capture run and ratings) | COMPLETE: capture 10/10 HTTP 200; human ratings n=10 single rater (usefulness 3.1, clarity 2.3) | experiments/results/p16-g4-answer-capture/; eval/g4-human-ratings-v1-filled.csv |
| 5 docs/evaluation.md | documentation-engineer | COMPLETE: groups 1-7 measured vs interpretation, threats, missing data, reproduction; LINKCHECK 156/0 | step5-evaluation-doc-documentation-engineer.md |
| Closing review | code-reviewer | review-02 APPROVE; independent G3 label review agrees 12/12; 3 minor (2 fixed, 1 deferred) | review-02.md |

Spend: about USD 0.12 (one EMR run) plus NAT hours until 2026-11-29T01:13:34Z; all else offline.

## Carried to Phase 17

- review-02 minor 3: answer-capture.sh `redacted` flag also set by CRLF header normalization (experiment-engineer);
  append ratings CSV sha256 to eval/raw/SHA256SUMS.
- review-01 minors: pin test checks shape, not hash; render() hardcoded header text (spark-engineer).
- README rows D07, D17 and line 410 still say docs/evaluation.md PENDING (documentation-engineer).
- Cleanup: partial curated dirs run-v1-75e02c42 and run-v1-6646ad4e; misplaced curated/artifacts/ copies (human).
- spark-part-b records label input_set=sample-v1 for real-data runs (pre-existing; infra-engineer).
- ECS execution-role kms:GenerateDataKey denial; review-15 non-blocking notes.
