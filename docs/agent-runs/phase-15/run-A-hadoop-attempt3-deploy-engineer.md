# Phase 15, Experiment A hadoop stage, attempt 3: deploy-engineer report (condensed)

Assembled by the orchestrator from deploy-engineer's final reports, 2026-11-26 (UTC). Account ID redacted. Negative results kept (CLAUDE.md law 7).

## Dispatch 1 (BLOCKED-ON, no AWS change)

deploy-engineer refused to start because plan 3's checksum (abef5f4f...) was not in a committed human-gate.md: commit fc2be01 touched only plan-infra-engineer.md, and the gate line existed only as an uncommitted edit. The human committed it in 8d0fc11. Other preflight checks passed: AWSServiceRoleForEMRCleanup exists (path /aws-service-role/elasticmapreduce.amazonaws.com/); hadoop jar at the fc2be01 key, 10723441 bytes; no active clusters.

## Dispatch 2 (FAILED)

At the human's request, the three values the human checks (AWS_PROFILE=scholarchain-pipeline-runner, SCHOLARCHAIN_HADOOP_JAR_URI at the fc2be01 key, SCHOLARCHAIN_PIPELINE_RECORD_FILE) were written inline in the prompted command.

```text
STATUS: FAILED
Run ID: run:v1:8b445b86c684015e4ff5c293a82080ae232b759547a916db3768f9fc64fc3023
Execution: dev-hadoop-8d0fc1190a13-8b445b86c684015e, 03:00:59.657Z to 03:02:01.525Z, FAILED (ClusterCreationFailed)
git_sha 8d0fc1190a13 (HEAD); jar_git_sha fc2be01e62c0 (allowed ancestor; docs-only diff); profile default
(reducers 2, export 2, shuffle 4, cooldown 0); input set sample-v1; snapshot sample-manifest-v1; script exit 4.
Cluster j-07977811SJIC2KTPMJ9A: created 03:00:59.851Z, STARTING with MASTER 1 x m5.xlarge and CORE
2 x m5.xlarge PROVISIONING (0 running) at 03:01:22Z, then TERMINATED_WITH_ERRORS at 03:01:47.649Z:
"VALIDATION_ERROR: Service role scholarchain-dev-emr-service has insufficient EC2 permissions"
(ErrorDetails empty; no EC2 action named). Instances 0, NormalizedInstanceHours 0, steps none, no output.
The attempt-2 blocker (EMR cleanup service-linked role) is resolved: validation passed that check.
Script printed state=UNKNOWN because the runner role lacks elasticmapreduce:ListInstanceGroups
(AccessDeniedException on cluster/j-07977811SJIC2KTPMJ9A); this explains FAILED-CLUSTER-UNVERIFIED in
attempts 2 and 3. Termination verified independently with the read-only profile (TERMINATED_WITH_ERRORS;
no active clusters at 03:04:28Z).
Record reports/deployments/phase-15/A-hadoop-attempt3.record (status=FAILED-CLUSTER-UNVERIFIED, steps
empty); evidence reports/deployments/phase-15/A-hadoop-attempt3-evidence/ (2 describe-cluster snapshots,
empty steps and instances, execution description and history, alarms [], SHA256SUMS). Exact account grep:
0 matches in the record and evidence.
Alarms: none in ALARM at collection (~03:03Z). Cost: EMR about USD 0.00; NAT about USD 0.05/h accruing.
Blocking-candidate prefix for ResolveMain: none (no job ran).
```

## Orchestrator notes

- Three consecutive cluster-creation failures, each with a different root cause; each earlier fix held (AddTags grant, step-ID and redaction, service-linked role).
- The IAM module attaches AmazonEMRServicePolicy_v2 to scholarchain-dev-emr-service (modules/iam/main.tf:192-195), and the network module tags the data subnets and the three EMR security groups with for-use-with-amazon-emr-managed-policies=true (modules/network/main.tf:96, :257, :266, :275). The missing EC2 permission is not evident from the code; routed to infra-engineer for a CloudTrail-backed diagnosis (read-only lookup of the denied EC2 call) and a whole-policy check against the EMR v2 requirements, together with the runner-role ListInstanceGroups gap.
