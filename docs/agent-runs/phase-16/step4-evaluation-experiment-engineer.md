# Phase 16 step 4: evaluation suite (groups 1-7): experiment-engineer report (condensed)

Assembled by the orchestrator from experiment-engineer's final report, 2026-11-29 (UTC). Offline at HEAD f9106c2;
USD 0; no commit by the agent.

```text
STATUS: COMPLETE (human rating sheet open)
Files: experiments/phase-16/eval/ - manifest.yaml, results.md (Part 1 measured facts; Part 2 interpretation and
threats), human-commands.md, g4-human-rating-sheet-v1.csv, inputs/ (g4 benchmark cases v1, g5 cost estimates v1),
tools/ (derive.py, g2_provenance_audit.py, g6_factory_count.py, g7_verify_checksums.sh, redact-copy.sh),
raw/ (7 files + SHA256SUMS, frozen before interpretation), derived/ (19 TSV).
Observed by the agent: sbt -batch check exit 0 (780 tests, 0 failed, 0 errors, 2 skipped); GraphRagBenchmarkSuite
23/23, RagGroundingSuite 16/16, PromptInjectionSuite 7/7; "[make-plots] RESULT status=REPRODUCED";
"[g7-verify] RESULT manifests_ok=23 manifests_failed=0"; "[derive] RESULT status=REPRODUCED files=19";
g2 audit "checks_total=29 checks_nonzero=0"; sha256sum -c raw/SHA256SUMS OK; no 12-digit number in eval/.

1 ER - MEASURED (gold, n=48) + coverage-only (real): P 0.889 [0.565, 0.980], R 0.348 [0.188, 0.551], F1 0.500,
  coverage 0.500, unresolved 0.500; F1 by path exact-id 0.923, deterministic 0.364; probabilistic coverage 0;
  llm-adjudicated n=0. Gold numbers from the human's committed 2026-11-24 run (ER code unchanged since).
  Real run 30500/1603/25881/157527 of 215511 (unresolved 0.731), unlabeled.
2 Graph - MEASURED on the full real Part A export (step 1 download): 36594 edges, 23150 researchers; dangling
  endpoints 0; duplicate edges 0; supporting-work count = joint count 36594/36594; provenance complete 36594/36594;
  orphan researchers 795 (0.0343); dangling ER accepted links 1/30207; EMR invariants 0 (Part A 24, Part B 15);
  path statuses 4/1/2/1. Seeded sample of 20 edges traced to DBLP keys and venue prefixes (raw XML not local).
3 Retrieval - NOT_MEASURED: modules/rag has no ranked-retrieval harness (no Recall@K/MRR/nDCG code) and no relevance
  labels. Needs rag-engineer, then independent label review.
4 Answers - PARTIAL (fixture data, template synthesizer, no LLM): claim support 10/10 [0.722, 1.000]; edge 2/2;
  path 1/1; numbers 10/10; IDs 15/15; abstentions 6/6; false abstentions 0/7; refusals 2/2; injected
  contradictions caught 3/3. Supporting-publication validity and human rubric NOT_MEASURED. Independence gate not
  met: the benchmark was written in the same Phase 09 change as the pipeline it tests.
5 Performance - MEASURED (frozen Phase 15 data): D 2xx p99 113/267/203/509 ms at c1/c3/c5/c10; 2xx 2.0 rps
  (rate-limit cap); 0 5xx; scale-out delay [160, 536] s sample, [138, 558] s real; scale-in [118, 217] s and
  [193, 327] s; F4 downtime 38.0 s; itemized cost estimate total USD 4.02.
6 Factory - MEASURED by stated regex rules (approximate): 28 review cycles, 14 first-pass APPROVE; 23 repair
  iterations; 12 BLOCKED-ON; 61 guard-block lines (overcounted); 24 manual interventions; severity lines
  23/38/5/124.
7 Reproducibility - MEASURED (tests, plots, checksums); pipeline replay and deployment cited from existing records.
Disclosed: R3 and R5 each ran once before a rule was added; first outputs replaced before the freeze (manifest).
Limitations: single runs; no LLM in fixture runtime; retrieval not evaluated.
Manual: human rating sheet; commit experiments/phase-16/eval.
Next gate: independent label review; documentation-engineer docs/evaluation.md; code-reviewer APPROVE.
```
