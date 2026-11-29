# Phase 16 step 3: NAT-off plan and review-16 comment fix: infra-engineer report (condensed)

Assembled by the orchestrator from infra-engineer's final report, 2026-11-29 (UTC). Authority: phase-15
human-gate.md "Phase 15 NAT decision (2026-11-28)"; phase-16 prompt.md step 0; trigger: step 2 COMPLETED (e3ddaef).

```text
STATUS: COMPLETE (plan.sh exit 4 = DESTRUCTIVE by design; human sign-off required)
Comment fix: scripts/run-bounded-pipeline.sh:170-178 (+6/-3, comment only). Now states the cap does not cover the
max-degree bound (163 would need >= 326 rounds) and assumes degeneracy well below 100, as observed on dblp-real-10k
(kcoreRounds 44, max coreness 12). SPARK_KCORE_MAX_ROUNDS=200 unchanged; behaviour unchanged.
bash -n: BASH_N_OK.
check.sh --skip-sbt: "[check] RESULT status=INCOMPLETE git_sha=e3ddaef8c88a... failed=none skipped=8" (sbt skipped);
PG-RESULT pass=92 fail=0; datasets RESULT PASS passed=382 failed=0 warnings=7; validator RESULT: PASS;
terraform test 34 passed, 0 failed; STATIC-OK create_before_destroy on aws_route_table.data, aws_route.data_nat_egress.
Plan: fmt OK, validate OK. "Plan: 0 to add, 5 to change, 4 to destroy."
File infra/terraform/envs/dev/plans/dev-e3ddaef8c88a-20261129T010042Z.tfplan
sha256 fea2afef4aa9bedadb021b92d90a86746947940090a0997222c09ba634c385ca
Destroy: module.network.aws_eip.nat[0], aws_nat_gateway.data_egress[0], aws_route.data_nat_egress[0],
aws_route_table.data[0].
Change in place: aws_route_table_association.data[0], data[1] (data subnets move to the existing private route
table); aws_vpc_endpoint.s3 and .dynamodb (route_table_ids drops the data table only; gateway routes kept);
module.runtime.aws_ecs_cluster.this (containerInsights enabled -> disabled).
Stateful replacements/destroys: none. IAM: none (endpoints flagged policy-bearing fail-closed; diff is
route_table_ids only). Security: none. Saving about USD 0.05/h plus NAT data processing and Container Insights metrics.
Read-only: list-clusters --active empty.
Risks: future EMR managed-scaling runs need NAT back on; ECS/ContainerInsights dashboard widgets go empty; checkov
not on PATH (security scan not run); terraform registry MCP unavailable (no provider change); plan named after
e3ddaef while the comment edit was uncommitted (Terraform inputs identical).
Apply (human): from infra/terraform/envs/dev: terraform apply plans/dev-e3ddaef8c88a-20261129T010042Z.tfplan
(a saved plan embeds the tfvars values; -var-file is rejected with a saved plan).
Next gate: human sign-off and apply; code-reviewer covers the comment diff in the Phase 16 closing review;
read-only post-apply check (no NAT gateway, containerInsights disabled).
```

## Apply outcome (orchestrator, from infra-engineer's re-plan report)

- First human apply attempt failed at the S3 backend ("No valid credential sources found"); the retry with
  AWS_PROFILE=scholarchain-admin was refused as "Saved plan is stale".
- Re-plan: dev-e3ddaef8c88a-20261129T013411Z.tfplan, sha256 408bee22609865ff759c2fef55a5b2a8cefcbdb2b1bb8e39724e3bd11dda71bd:
  "No changes. Your infrastructure matches the configuration." (0/0/0, no drift).
- Read-only evidence: nat-0bb4373bb3aed6053 deleted 2026-11-29T01:13:34Z (one DeleteNatGateway in CloudTrail at that
  time); ECS cluster scholarchain-dev containerInsights=disabled; neither remaining EIP is the NAT EIP.
- Conclusion: one of the human's apply attempts applied the 0/5/4 plan (the stale refusal is consistent with the state
  having moved on). Which attempt is not determined (state and CloudTrail identities not read). The earlier belief
  that the first attempt changed nothing was wrong.
