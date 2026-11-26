# Phase 15 review round 6: code-reviewer (narrow re-review of round-5 F1 and F2)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-25.

VERDICT: APPROVE (no findings)

- F1 FIXED: pg_extract_step_ids (scripts/lib/pipeline-gates.sh:381-385) requires a quote directly before StepId or Id, is case-sensitive, and requires s-[A-Z0-9]{8,24} followed by a closing quote; no non-step "Id" with an s- value occurs in this execution's history (execution input keys, the TerminateStartingCluster ItemSelector j- IDs, createCluster/DescribeCluster j-, ig-, if- IDs; DescribeStep has one Id, the step ID); StepIds come only from AddJobFlowSteps or CancelSteps; both callers use extract_step_ids (run-bounded-pipeline.sh:870, :918, :970). A ripgrep stand-in over the check.sh fixtures matched the expected results (A, B, C in order; D for the timeout; nothing for j- IDs, the 12-digit bucket name, or bare s- text).
- F2a FIXED: the output (iam/outputs.tf:51-60) iterates the same data source whose .json is the inline policy (main.tf:782-786), with no source or override documents, so deleting the dynamic block (main.tf:671-683) fails step_functions_iam.tftest.hcl:48.
- F2b FIXED: the six wiring checks (check.sh:526-538) match the script text; reverting extract_step_ids or removing the redaction turns them red (textual checks; acceptable).
- No new problem: write_record runs only after the account is set (:520-521); ownership clean.

Observed by the reviewer: bash -n on three scripts; terraform fmt -check. Not observed (guard or fence): terraform validate this round (round 5 observed "Success!"), check.sh gate 3b (owner: 70/0), terraform test (owner: 15 passed).

Non-blocking: stale comments at run-bounded-pipeline.sh:868 and check.sh:501 ("only StepId"); infra-engineer, on next touch.
Risk outside the diff: the untracked reports/deployments/phase-15/A-hadoop-attempt1.record still holds the account ID until the human redacts it.
