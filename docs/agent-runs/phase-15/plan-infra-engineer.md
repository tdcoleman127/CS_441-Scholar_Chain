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

## Plan 2: IAM createCluster grants plus NAT on (after run A attempt 1 failed)

Attempt 1 at efcdaac (FAILED, negative result kept): plan.sh exited 3 at step 1, terraform fmt -check on the
human-owned dev.tfvars (adding enable_nat_gateway = true changed the alignment block). The human ran
terraform fmt; the orchestrator verified fmt -check passes.

Attempt 2 (COMPLETE), git_sha efcdaac45b9c0728344b345ae3df8bcd71c86c6d, tree clean under infra/terraform:

```text
Plan file: infra/terraform/envs/dev/plans/dev-efcdaac45b9c-20261126T014837Z.tfplan
PLAN-SHA256: 816fddd2f5a8896968a1b19ec9dfefcb1608a1a64b63dfc2287f7dd85e018dca
Plan: 4 to add, 5 to change, 0 to destroy. ACTION-COUNTS create=4 update=5 destroy=0 replace=0;
STATEFUL-ACTION none; DESTRUCTIVE none; SECURITY-ACTION none. -lock=false (read-only).
Creates: aws_eip.nat[0]; aws_nat_gateway.data_egress[0] (public subnet 0); aws_route_table.data[0];
aws_route.data_nat_egress[0] (0.0.0.0/0 to the NAT, data route table only).
Updates in place: step-functions role policy (+TagOwnClustersOnCreate AddTags,
+AttachAutoTerminationOnCreate PutAutoTerminationPolicy, +AttachManagedScalingOnCreate
PutManagedScalingPolicy, each on cluster/* with ResourceTag scholarchain:environment = dev; existing
statements unchanged); 2 data route-table associations move private -> data (in place, not replaced);
s3 and dynamodb gateway endpoints add the data table to route_table_ids (policies unchanged).
Unchanged: app-subnet associations, private route table (no default route), all security groups,
ECS, ALB, ECR. Output pipeline.nat_gateway_enabled false -> true.
Risk: during apply the data subnets may briefly lack gateway routes; apply only with no pipeline run active.
Cost (estimated): NAT about USD 0.05/h plus USD 0.045/GB; about USD 36/month if left on; final plan turns it off after B.
```

## Plan 3: EMR cleanup service-linked role (after run A attempt 2 failed EMR validation)

```text
git_sha 98ad0482c78a3f3ec085785b55be7f0b7fe6a74d, tree clean under infra/terraform
Plan file: infra/terraform/envs/dev/plans/dev-98ad0482c78a-20261126T023317Z.tfplan
PLAN-SHA256: abef5f4fdec0cb276c636ae3d643cad1ec3834c8579d4e4cbf36489f4de88d63
Plan: 1 to add, 0 to change, 0 to destroy. ACTION-COUNTS create=1 update=0 destroy=0 replace=0;
STATEFUL-ACTION none; DESTRUCTIVE none; SECURITY-ACTION none. -lock=false (read-only).
Create: module.iam.aws_iam_service_linked_role.emr_cleanup[0], aws_service_name elasticmapreduce.amazonaws.com
(AWSServiceRoleForEMRCleanup; AWS-defined permissions). tags_all from provider default tags:
scholarchain:cost-center, environment=dev, managed-by=terraform, owner=infra-engineer, project=scholarchain.
Watch at apply: a tagging error after creation would taint the resource; report it rather than re-applying.
No other change; no output change; NAT stays on.
```

## Plan 4: EMR v2 managed-policy tag; runner describe-cluster actions (after run A attempt 3 failed)

```text
git_sha 398d5ea79925a9635b531ca05ac1688768a846e8, tree clean under infra/terraform; steps 0-5 OK; first attempt
Plan file: infra/terraform/envs/dev/plans/dev-398d5ea79925-20261126T104205Z.tfplan
PLAN-SHA256: 389a50fa4366de691c67cd65282560489b769cae251fe359b6d1df8263b8086a
Plan: 0 to add, 3 to change, 0 to destroy. ACTION-COUNTS create=0 update=3 destroy=0 replace=0 unparsed=0;
IAM-ACTION update module.iam.aws_iam_role_policy.pipeline_runner[0]; SECURITY-ACTION none;
STATEFUL-ACTION none; DESTRUCTIVE none. -lock=false (read-only). No output changes.
1. update in place module.iam.aws_iam_role_policy.pipeline_runner[0]: InspectOwnClusters adds
   elasticmapreduce:ListInstanceGroups and elasticmapreduce:ListBootstrapActions (resource cluster/*,
   env-tag condition, Sid unchanged); other statements unchanged.
2. update in place module.network.aws_vpc.this: tags and tags_all gain
   for-use-with-amazon-emr-managed-policies = "true"; no replacement.
3. update in place module.workflow.aws_sfn_state_machine.pipeline: CreateCluster.Parameters.Tags gains
   {Key = for-use-with-amazon-emr-managed-policies, Value = true}; other 5 tags and fields unchanged.
Risk: with the VPC tagged, the v2 policy may let EMR create an emr-service-vpce endpoint or EMR-tagged SGs
outside Terraform; read-only inventory after attempt 4. Cost: none; NAT stays on.
```

## Plan 5: EMR primary and core security-group egress (after run A attempt 4 BOOTSTRAP_FAILURE)

```text
git_sha 602d2b1a8a01edef2fbfa64dc2b5c231db2122ba (human-gate.md-only commit on top of ba84596; Terraform
identical), tree clean under infra/terraform; steps 0-5 OK; first attempt
Plan file: infra/terraform/envs/dev/plans/dev-602d2b1a8a01-20261126T191333Z.tfplan
PLAN-SHA256: c6760545009d5645d9c469c9b53a146d17ad5f880c3f2bf78969cf3fde8510a2
Plan: 2 to add, 0 to change, 0 to destroy. ACTION-COUNTS create=2 update=0 destroy=0 replace=0 unparsed=0;
IAM-ACTION none; SECURITY-ACTION create emr_nodes_all["emr_core"] and ["emr_primary"];
STATEFUL-ACTION none; DESTRUCTIVE none. -lock=false (read-only). No output changes.
1. create module.network.aws_vpc_security_group_egress_rule.emr_nodes_all["emr_core"]: -1, 0.0.0.0/0,
   on scholarchain-dev-emr-core.
2. create module.network.aws_vpc_security_group_egress_rule.emr_nodes_all["emr_primary"]: -1, 0.0.0.0/0,
   on scholarchain-dev-emr-primary.
Nothing else: no state machine, VPC, SG, NAT, route, endpoint, IAM, or runtime change. Cost: none.
```

## Plan 6: NAT off after Experiment B (enable_nat_gateway = false in the human's dev.tfvars)

```text
git_sha 1585b1e2a8b3b37ee191e99a53c352cb658a511d, tree clean under infra/terraform; steps 0-5 OK; first attempt
Plan file: infra/terraform/envs/dev/plans/dev-1585b1e2a8b3-20261127T041942Z.tfplan
PLAN-SHA256: 1ac1ddc7f1fcd9777da860234d58a0bd4aa8bca77ed9f764e7f03201655b8a47
Plan: 0 to add, 4 to change, 4 to destroy. ACTION-COUNTS create=0 update=4 destroy=4 replace=0 unparsed=0;
plan.sh exit 4 (destructive plan, human sign-off required, by design); STATEFUL-ACTION none; SECURITY-ACTION none;
IAM-ACTION (policy-bearing) update on the s3 and dynamodb endpoints (route_table_ids only; policy unchanged).
DESTRUCTIVE: aws_eip.nat[0], aws_nat_gateway.data_egress[0], aws_route.data_nat_egress[0], aws_route_table.data[0].
In place: route_table_association.data[0] and [1] move data table -> private table; s3 and dynamodb gateway
endpoints drop the data table from route_table_ids. Output pipeline.nat_gateway_enabled true -> false.
Destroy order safe (dependents update before the data table is destroyed; AWS refuses otherwise). No EMR, SG,
state machine, IAM, ECS, ALB, or subnet change. Saves about USD 0.05/h. EMR must not run again without NAT.
```

Plan 6 apply (human): PARTIAL FAILURE. Terraform destroyed aws_route_table.data[0] before updating the gateway endpoints; ModifyVpcEndpoint on vpce-03e844ef3d8463f2b (s3) and vpce-002e38bdcf1ba5e7e (dynamodb) returned InvalidRouteTableId.NotFound for rtb-042c34e5155c44185. AWS permits deleting a route table used by gateway endpoints (it drops the endpoint routes), so infra-engineer's "destroy order safe" claim was wrong. Orchestrator read-only check after the apply: NAT nat-064f7c6b60f3b4a9d deleted; NAT EIP released (remaining EIPs are 2 ServiceManaged=alb); 3 route tables, none with a NAT route; both endpoints available on [rtb-0dc6d877a3fc82175] only (the intended end state).

## Plan 7: verification after the partial plan-6 apply

```text
git_sha 1585b1e2a8b3b37ee191e99a53c352cb658a511d, tree clean under infra/terraform; steps 0-5 OK
Plan file: infra/terraform/envs/dev/plans/dev-1585b1e2a8b3-20261127T042632Z.tfplan
PLAN-SHA256: 4b46480552db1f36573d28a02714f991dd7923e76b782ff571ea71927beee0b9
"No changes. Your infrastructure matches the configuration." PLAN-EXIT 0; ACTION-COUNTS all 0; IAM, SECURITY,
STATEFUL, DESTRUCTIVE none; RESULT status=OK. No drift section (refreshed endpoint route_table_ids equal config).
Stored state may still hold the old endpoint route-table list until a refresh-only apply (optional, human).
Proposal (not applied): lifecycle create_before_destroy on aws_route_table.data and aws_route.data_nat_egress so
dependents update before the destroy on the next NAT toggle (option A); alternatives: two-step toggle, or document.
```

## Plan 8: extension bundle, EMR-only toggles (NAT on, Container Insights on, Spark Scala 2.13 bootstrap)

```text
git_sha a49e6768c524, tree clean under infra/terraform; steps 0-4 OK; plan.sh exit 4 (replacement present,
human sign-off required); first attempt; read-only, unlocked.
Plan file: infra/terraform/envs/dev/plans/dev-a49e6768c524-20261127T212649Z.tfplan
PLAN-SHA256: 9285279a567a6bdd76ab889b66f67b62201f577d20b7a8ed3b2a88f2e7656da1
Plan: 13 to add, 9 to change, 1 to destroy. ACTION-COUNTS create=12 update=9 destroy=0 replace=1 unparsed=0.
SECURITY-ACTION none. STATEFUL-ACTION creates only (release-loader log group, embedding queue, embedding DLQ).
DESTRUCTIVE: replace aws_ecs_task_definition.this["worker"] (adds SCHOLARCHAIN_EMBEDDING_QUEUE_URL; not stateful;
worker desired 0).
Creates (12): release-loader role and policy; NAT EIP, NAT gateway, data route table, data NAT route; embedding
DLQ alarm; release-loader log group; S3 object artifacts/spark-dist/bootstrap-spark-scala213.sh; embedding queue,
DLQ, redrive allow policy.
Updates (9): ecs_execution policy (+1 log stream); worker_task policy (+4 statements: consume embedding queue,
PutVectors on 5 indexes, semantic-context PutObject, PutItem on run-ledger and artifact-registry); 2 data subnet
associations; S3 and DynamoDB endpoints (add data table; private stays); dashboard (experiment C widget); ECS
cluster containerInsights enabled; state machine (+CreateClusterSparkScala213 with BootstrapActions, +ValidateInput
choice; plain CreateCluster unchanged).
Outputs: messaging gains embedding queue/DLQ; pipeline.nat_gateway_enabled true; pipeline.spark_scala213
(bootstrap_uri, dist_uri); new release_loader; role_arns.release_loader.
Exact match with review-13's toggle-off list plus NAT on, Container Insights on, Spark bootstrap. No Neptune,
interface-endpoint, autoscaling, security-group or stateful change.
Cost: NAT ~0.045/h + EIP ~0.005/h + Container Insights ~0.01-0.02/h (estimates); EMR billed per run.
```
