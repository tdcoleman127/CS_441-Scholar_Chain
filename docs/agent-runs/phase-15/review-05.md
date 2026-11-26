# Phase 15 review round 5: code-reviewer (IAM createCluster grants and step-ID repair)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-25. Scope: infra-engineer's repair after Experiment A attempt 1 failed (AddTags denied; account ID in the record as a fake step ID).

VERDICT: REQUEST_CHANGES (1 MAJOR, 1 MINOR)

| # | Severity | Where | Finding | Owner |
|---|---|---|---|---|
| F1 | MAJOR | scripts/lib/pipeline-gates.sh:375-378 (used at run-bounded-pipeline.sh:870, :918) | the extractor takes only "StepId", which exists only via the AddStep ResultSelector on success; a failed or timed-out step's ID appears only as "StepIds" (TaskSubmitted) or "Id" (TaskFailed cause), so a FAILED record omits the failing step and its counters | infra-engineer |
| F2 | MINOR | step_functions_iam.tftest.hcl:41-60; check.sh gate 3b | tests assert on the local list and on library functions, so deleting the dynamic statement block or reverting the wiring in run-bounded-pipeline.sh keeps them green | infra-engineer |

Checked and holding: AddTags with elasticmapreduce:ResourceTag on cluster/* follows the EMR Management Guide example (aws:RequestTag not required); attempt 1's denial fits a missing grant; nothing else evidently missing for createCluster.sync; PutManagedScalingPolicy has no doc citation (low risk, dev-tag scoped; human's call); pg_redact_account replaces every occurrence, re-checks, refuses malformed input, and the record format is unchanged; ownership clean.

Observed by the reviewer: bash -n on three scripts; terraform fmt -check; terraform validate (dev) "Success!". Not observed: check.sh gate 3b 61/0 and terraform test 14 passed (owner-reported); 5 new gate-3b cases and 1 tftest run with 4 asserts counted.
