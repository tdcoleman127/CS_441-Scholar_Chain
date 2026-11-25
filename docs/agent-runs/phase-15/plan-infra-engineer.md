# Phase 15, Step 3: infra-engineer plan report (condensed)

Assembled by the orchestrator from infra-engineer's final reports, 2026-11-25. Account ID and SSO role suffix redacted.

Attempt 1 (FAILED, negative result kept): `bash scripts/plan.sh dev` exited 2 in step 0: "Error when retrieving token from sso: Token has expired and refresh failed". No plan produced. The human ran `aws sso login --sso-session scholarchain`; the orchestrator verified the read-only identity.

Attempt 2 (COMPLETE), at git_sha 3ac92ba5dac92aba90c5bc84d677669a71875866, tree clean under infra/terraform:

```text
Plan file: infra/terraform/envs/dev/plans/dev-3ac92ba5dac9-20261125T214659Z.tfplan
PLAN-SHA256: b3440cb71c0cef9fac83b2fdd608ace435ddbd1fe9c3bb4a1d99526227bdcf02
Plan: 2 to add, 1 to change, 0 to destroy. PLAN-EXIT 2 (changes present); plan.sh exit 0.
STATEFUL-ACTION none; DESTRUCTIVE none; SECURITY-ACTION none;
ACTION-COUNTS create=2 update=1 destroy=0 replace=0 unparsed=0. Plan ran with -lock=false (read-only).

1. create module.iam.aws_iam_role.pipeline_runner[0] (scholarchain-dev-pipeline-runner, max session 3600 s)
2. create module.iam.aws_iam_role_policy.pipeline_runner[0] (inline run-bounded-pipeline)
3. update in place module.workflow.aws_sfn_state_machine.pipeline: CreateCluster gains
   ManagedScalingPolicy.ComputeLimits {Instances, Min 2, Max 3, MaxOnDemand 3, MaxCore 3}; nothing else.
Outputs: pipeline gains emr_managed_scaling and nat_gateway_enabled = false; new pipeline_runner_role_arn;
role_arns gains pipeline_runner. No network, ECS, ALB, or ECR change.

IAM: trust sts:AssumeRole for exactly the ScholarChainAdmin SSO role in this account. Inline policy:
states:StartExecution on scholarchain-dev-pipeline only; read-only inspection of the state machine,
its executions, and env-tagged clusters; elasticmapreduce:ListClusters on *; s3:ListBucket on the
curated bucket (bounded-smoke/*); s3:GetObject on samples/*, logs/emr/*, bounded-smoke/*, artifacts/*;
kms:Decrypt via S3 only. No other write action, no iam:PassRole.

Validation in plan.sh: fmt check OK, init OK, validate OK. Security scan not run (no scanner on PATH).
Risk: jars and conf files must be uploaded under the artifacts/ key prefix, or the preflight fails
(exit 3, no execution).
Cost: none for this plan; EMR billed per run; NAT stays off.
```
