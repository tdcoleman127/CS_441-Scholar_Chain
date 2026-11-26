# Phase 15, Experiment A hadoop stage, attempt 2: deploy-engineer report (condensed)

Assembled by the orchestrator from deploy-engineer's final report, 2026-11-26 (UTC). Account ID redacted. Negative result kept (CLAUDE.md law 7).

```text
STATUS: FAILED
Run ID: run:v1:0861241024d2dae4989d66f01341eeaf29da8e298c225196f60f280a72e422f9
Execution: dev-hadoop-50e3ad334745-0861241024d2dae4, 02:09:18.520Z to 02:10:19.511Z, FAILED (ClusterCreationFailed)
git_sha = jar_git_sha = 50e3ad3347458d43a5748745c0ec061edc126643; profile default; input set sample-v1;
snapshot sample-manifest-v1; script exit 4; preflight steps 0-5 OK.
Cluster j-01769222KGVVWRO3JLLD (emr-7.14.0) created and tagged (the AddTags fix works), then
TERMINATED_WITH_ERRORS 2.5 s later: "VALIDATION_ERROR: Service-linked role 'AWSServiceRoleForEMRCleanup'
for EMR is required. Please create this role directly or add permission to create it in your IAM entity."
Read-only iam get-role AWSServiceRoleForEMRCleanup: NoSuchEntity.
No instances (NormalizedInstanceHours 0), no steps, no output. Termination verified independently
(state TERMINATED_WITH_ERRORS at 02:09:21Z and 02:11:49Z; no active clusters at 02:12:37Z).
The script printed state=UNKNOWN and wrote status=FAILED-CLUSTER-UNVERIFIED although the cluster had
terminated (likely a runner-profile describe failure or race; routed as a low-priority script item).
Record reports/deployments/phase-15/A-hadoop-attempt2.record: steps= empty, buckets masked
xxxxxxxx<last4>, 0 account matches (the redaction fix works).
Evidence: reports/deployments/phase-15/A-hadoop-attempt2-evidence/ (execution description and history,
two describe-cluster snapshots, empty instances and steps, alarms, SHA256SUMS).
Gaps: elasticmapreduce:GetManagedScalingPolicy is AccessDenied for ScholarChainReadOnly; the installed
CLI has no emr list-instance-groups (use describe-cluster InstanceGroups or list-instances).
Alarm scholarchain-dev-pipeline-failed in ALARM from 02:11:45Z (this execution).
Cost: EMR about USD 0.00; NAT about USD 0.05/h accruing (window open).
Routed: AWSServiceRoleForEMRCleanup via Terraform (aws_iam_service_linked_role) to infra-engineer;
security change approved by the human at plan sign-off. Rerun as attempt3 with a new record path.
```
