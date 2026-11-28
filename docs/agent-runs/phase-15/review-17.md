# Phase 15 extension review round 17: code-reviewer (closing review, 9f174de..ab5ca5b)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-28 (UTC).

VERDICT: APPROVE (4 MINOR, non-blocking)

Scope: part-b attempt 2 and B-real attempt 2 evidence and records; orchestrator run reports; experiments/phase-15/**.

- Check 1 (traceability): more than 25 values spot-checked against raw files, all matching: step durations
  252.5/840.1/602.1 s (B-real #2) and 172.3 s (part-b #2); cluster times 08:02:45Z, 08:07:37.711Z, 08:48:32Z, NIH 32;
  part-b cluster 07:48:52Z-07:58:36Z; all 11 instance-group samples and derived scale marks; ContainerPending
  21/70/70/378/109 then 0; part-b kcoreRounds 44, 13 coreness counts, communities 7233/74/815, cross-community 7381,
  endpoint-missing 4, 15 invariants; B-real counters (9520, 28414, 37436, 17/11/6, 21899/1308, 15554/215511, 350816);
  run IDs and record windows of all 7 extension manifests; B-real #1 leftover objects 231.
- Checks 2, 3, 4, 6, 7 pass: negative results kept (part-b #1, F1 rerun, B-real #1, F3b #1); C, live E, F5 NOT RUN;
  NOT_OBSERVED where evidence is missing; node times attributed to deploy-engineer; captions name datasets;
  derive_plots.py standard library and deterministic; no account ID or key material; ownership respected.
- Check 5 partly met (finding 1).

Findings (all MINOR):
1. results-summary.md:433 (limitation 10), :42, :46; plan.yaml:172: the human decision "NAT stays on until the
   Phase 16 part-b rerun" is not recorded; plan.yaml still says "NAT off" after B-real. Owner: human records the
   decision in human-gate.md, then experiment-engineer.
2. results-summary.md:9, :78, :80, :437: says the two attempt-2 manifests are uncommitted and refused by
   run-experiment.sh; both are committed at ab5ca5b. Owner: experiment-engineer.
3. results-summary.md:42: NAT window 2 "at least about 23 h" should be "at most about 23.3 h" (as :46 says).
   Owner: experiment-engineer.
4. run-A-real-partb-B-real-attempt2-deploy-engineer.md:30: cluster start 08:02:55Z; raw describe says 08:02:45Z.
   Owner: orchestrator. Fixed by annotation in the closing change set.

Repairs (closing change set, 2026-11-28): findings 1-3 fixed by experiment-engineer in results-summary.md and
plan.yaml (limitation 10 cites human-gate.md "Phase 15 NAT decision (2026-11-28)"; manifest-uncommitted claims
removed; NAT window 2 "at most about 23.3 h"); agent observed `[make-plots] RESULT status=REPRODUCED` and account-ID
grep 0 on both files. Finding 4 annotated by the orchestrator. Narrow text fixes; no re-review round.

Observed by the reviewer: git diff/log over the range; empty code diff 89e77b4de751..ce6209f over modules/, build.sbt,
project/; 12-digit and key-material grep over the diff (only Hadoop byte counters match).
Not observed (fence): sha256sum -c of SHA256SUMS (experiment-engineer observed OK), jq.
Not re-raised: review-16 comment minor (deferred to the NAT-off cycle to avoid a jar rebuild); review-15 notes.
