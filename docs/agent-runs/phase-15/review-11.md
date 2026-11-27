# Phase 15 review round 11: code-reviewer (narrow re-review of review-10 findings 1-3)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-27 (UTC).

VERDICT: APPROVE (no findings)

- Finding 1 resolved: QUESTION "Who are the coauthors of Alice Adams?" (query-load.sh:80). parse_answer_status (:153-159) is a leftmost regex, sufficient because QueryResponse serializes queryId, mode, status in order (ApiModels.scala:61-64); "overallStatus", "verificationStatus" and escaped \"status\" cannot match; body-escaped.json expectation ABSTAINED correct. ANSWERED path plausible: Presenter.scala:152-174; phase-14 human-gate.md:100 records smoke-test 9/9 PASS against this deployed fixture runtime with the same question and retrieval body. Body truncation targets body-$w only, never the auth header file.
- summary.expected re-derived independently: 26 rows, rows_malformed 2, measured 20, answered 8, abstained 1, refused 1, 40 lines.
- Finding 3 resolved: effective_end_us (:168-173) rounds up to the ms, caps at the planned end, floors at the measurement start; interrupted (8250 ms window, 1.333 and 0.606 rps) and warm-up-interrupted (0 ms, n/a) cases re-derived.
- Finding 2 resolved: A, B and F1 descriptions disclose windows filled after the run; lengths within 300.
- No regressions: key handling identical; caps before the first curl; time bounds unchanged; wrapper contract unchanged; ownership clean; 12-digit grep 0.

Observed by the reviewer: bash -n; account grep; description lengths; check count (101) by reading self_test(). Not observed (fence): --self-test.
Orchestrator replay: `bash load-tests/query-load.sh --self-test` final line `[query-load] SELF-TEST RESULT status=PASSED checks=101 failures=0`.
