# Phase 15, Step 2: infra-engineer report (condensed)

Assembled by the orchestrator from infra-engineer's final report, 2026-11-25. The first attempt stopped on an API usage limit before writing any file; this is the resumed run. No plan, no apply, no commit.

```text
STATUS: COMPLETE (D1, D2, D3, S1, item 5 implemented and tested offline)
OWNER: infra-engineer

FILES CREATED: scripts/lib/pipeline-gates.sh (sourced library of testable gate functions);
infra/terraform/envs/dev/tests/workflow_scaling.tftest.hcl; infra/terraform/envs/dev/tests/network_nat.tftest.hcl
FILES MODIFIED: modules/workflow/main.tf (D1: limits count core nodes only; output managed_scaling_policy);
modules/network/{main,variables,outputs}.tf (D2: count-gated NAT, EIP, data route table and default route;
gateway endpoints attach to every private route table; output data_egress); envs/dev/variables.tf
(enable_nat_gateway; validation max >= count); envs/dev/main.tf; envs/dev/outputs.tf (fmt alignment plus
two keys); envs/dev/dev.tfvars.example; scripts/run-bounded-pipeline.sh (S1, D3, item 5); scripts/check.sh
(gate 3b: bash -n on the library and 33 offline gate tests).

TEST RESULTS (check.sh --skip-sbt, exit 3 = INCOMPLETE only because sbt was skipped): gates 0-3 OK;
gate 3b PG-RESULT pass=33 fail=0; gate 4 validate-datasets 361 passed; gate 5 fmt OK; gates 6-7 validate OK;
terraform test 11 passed, 0 failed (runtime_mode 5, network_nat 2, workflow_scaling 4); gate 9 OK.
Security scan not run (no checkov, tfsec, or trivy on PATH).

SCRIPT GATES: S1 ignores only ?? and modified entries under reports/deployments/ and experiments/results/;
jar SHA must be HEAD or an ancestor whose diff to HEAD touches only experiments/, reports/, docs/agent-runs/;
record gets jar_git_sha and git_sha. D3 SCHOLARCHAIN_PIPELINE_PROFILE=default|burst: burst reducers 24
(cap 32), export partitions 8 (cap 16), Spark shuffle partitions 48 (cap 64), plus a final sleep 600 step
(cap 900); default unchanged (2/2/4, no cooldown). Item 5 SCHOLARCHAIN_PIPELINE_INPUT_SET (hadoop stage):
default sample-v1 unchanged; otherwise a committed datasets/input-sets/<name>.tsv (keys under samples/,
total <= 512 MiB, ContentLength checked, sha256 recorded not verified).

EXPECTED PLAN after commit: enable_nat_gateway=false: 2 add (pipeline-runner role and policy), 1 change
(state machine gains ManagedScalingPolicy Min 2 / Max 3), 0 destroy. enable_nat_gateway=true: 6 add
(plus EIP, NAT gateway, data route table, default route), 5 change (state machine, 2 route-table
associations, s3 and dynamodb gateway endpoints), 0 destroy.
IAM: none in the diff. PutManagedScalingPolicy not granted (Step Functions EMR IAM docs list only
RunJobFlow, DescribeCluster, TerminateJobFlows, iam:PassRole); if CreateCluster fails AccessDenied, the run
fails closed and a one-statement grant is the fix.

RISKS: NAT egress only, about USD 36/month if left on (must be turned off after the window); burst changes
part-file layout (compare by content; hadoop-engineer to confirm reducer-count independence); Spark
scale-out unlikely (maxExecutors=4 unchanged), hadoop burst is the dependable trigger; scale-in may need
more than 600 s; SSO role ARN trust breaks if the SSO role is recreated.
COST (estimated): burst run about USD 0.60-1.00; NAT 2-hour window about USD 0.10.
```
