# Phase 15 review round 7: code-reviewer (EMR cleanup service-linked role, describe-cluster stderr capture)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-26 (UTC).

VERDICT: APPROVE (1 MINOR, non-blocking; deferred by the orchestrator to a later infra-engineer touch)

- Service name: aws_iam_service_linked_role.emr_cleanup with aws_service_name elasticmapreduce.amazonaws.com (modules/iam/main.tf:637-641) yields AWSServiceRoleForEMRCleanup; matches attempt 2's EMR error, which offers creating the role directly as the first option; avoids granting iam:CreateServiceLinkedRole to the Step Functions role.
- default_tags: providers.tf applies required tags; the provider creates the role, then calls iam:TagRole. Reviewer expects IAM to allow tagging service-linked roles in the commercial partition (from memory; AWS docs not read in this session). If tagging were refused, the role would be created and marked tainted; safe fallback would be a provider alias without default_tags or ignore_tags. The human checks the apply output for a tagging error.
- stderr capture (run-bounded-pipeline.sh:930-936): exit behaviour unchanged; output account-redacted via pg_redact_account or withheld; capped at 600 bytes; goes only to stdout markers, never to the record.
- Tests: the check.sh wiring check would fail without the change.
- Ownership clean; cleanup precondition (deletion only after all EMR clusters terminate) documented; cleanup.sh terminates ScholarChain clusters first.

MINOR finding (infra-engineer, deferred): emr_service_linked_role.tftest.hcl:47, :56-66 with iam/outputs.tf:64-69: the toggle-off and count asserts are tautological (the output's count is computed only when the variable is true), so changing the resource count to a constant 1 keeps the test green. Fix: expose length(aws_iam_service_linked_role.emr_cleanup) unconditionally and assert 1 or 0.

Not observed by the reviewer (guard blocks -chdir): terraform validate, fmt -check, terraform test (owner: 17 passed); bash -n passed on both scripts.
Risks: the role is account-wide but held in dev state; terraform destroy fails while any EMR cluster in the account is active; plan 2 approval does not cover this change (new plan needed).
