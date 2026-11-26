# Phase 15 review round 8: code-reviewer (repair 4: EMR v2 managed-policy tag, runner describe actions)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-26 (UTC).

VERDICT: APPROVE (1 MINOR, non-blocking; deferred by the orchestrator to the next infra-engineer touch)

- Tag coverage: workflow/main.tf:96-97 merges for-use-with-amazon-emr-managed-policies=true into emr_cluster_tags; :152 uses it as CreateCluster Tags (sorted Key/Value list, deterministic). Attempt-3 CloudTrail shows cluster tags propagated to the RunInstances tagSpecificationSet (instance, network-interface, volume), so the new tag travels the same way. Subnets (network/main.tf:99-102) and 3 EMR SGs (:262, :271, :280) already tagged; VPC now tagged (:43). InstanceGroups only (workflow/main.tf:135-150), so no CreateFleet path.
- Existing IAM conditions: no TagKeys, ForAllValues, or ForAnyValue in modules/iam; RunJobFlow uses only RequestTag/scholarchain:environment (iam/main.tf:704-708); AddTags/Put* use only ResourceTag/scholarchain:environment (:663-682); the extra key cannot break them; cleanup.sh reads only scholarchain:environment.
- Runner grant (iam/main.tf:947-992): DescribeCluster, ListSteps, ListInstanceGroups, ListBootstrapActions on cluster/* in this account and Region, StringEquals ResourceTag scholarchain:environment; least privilege; ListInstanceFleets correctly omitted.
- Tests: every new assertion fails on revert (emr_v2_tags.tftest.hcl:81-87, :101; pipeline_runner_iam.tftest.hcl:48; service-linked-role count now from the resource, iam/outputs.tf:65-70, so the review-07 tautology is fixed). 20 run blocks across 7 files, consistent with the owner's 20 passed.
- Plan impact (expected, not observed): 3 in-place (VPC tags, state machine definition, runner policy); a VPC tag change does not replace; no replace triggers reference them.
- Ownership clean; script diffs comment-only (check.sh 24-25, 501-502, 620-621; run-bounded-pipeline.sh 868-870); no account ID or secrets.

MINOR finding (infra-engineer, deferred): stale comments at iam/main.tf:189-191 (says the network tags suffice; omits the aws:RequestTag requirement and the VPC tag) and network/variables.tf:99 (says subnets and SGs only). Documentation impact only; emr_v2_tags guards a revert.

Observed by the reviewer: terraform fmt -check (exit 0); terraform validate envs/dev "Success!"; bash -n on both scripts. Not observed: terraform test (guard fence; owner: 20 passed), plan.
Risks: the VPC tag lets the v2 policy perform VPC-scoped actions (SG creation, possibly endpoint actions; unverified); EMR-created resources would sit outside state, could block a VPC destroy or add hourly cost; mitigation is the read-only VPC endpoint and SG inventory after attempt 4, and a note in the cleanup procedure. The tag literal is duplicated (workflow/main.tf:96 vs network var.emr_managed_policy_tag). Attempt 4 may still surface another prerequisite.
