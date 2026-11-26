# Phase 15, Experiment A hadoop stage, attempt 4 (human hard cutoff): deploy-engineer report (condensed)

Assembled by the orchestrator from deploy-engineer's final report, 2026-11-26 (UTC). Account ID redacted. Negative result kept (CLAUDE.md law 7).

```text
STATUS: FAILED (hard cutoff reached; no attempt 5 authorized)
Run ID: run:v1:ef7a5b2b1809cce94feaae9755b951cc82584dfb4953ed69a9cbe08072477183
Execution: dev-hadoop-873acf8e3500-ef7a5b2b1809cce9, 11:11:02.976Z to 11:30:06.233Z, FAILED (ClusterCreationFailed)
git_sha 873acf8e3500 (HEAD); jar_git_sha ac1dbe6ccc20 (allowed ancestor; gate-only diff); profile default;
input set sample-v1; script exit 4. Three required values inline in the prompted command.
Cluster j-078537128NBRSDAMG11E: EC2 launched 3 x m5.xlarge at 11:11:11Z (plan 4's v2 tag fix works);
instances BOOTSTRAPPING ~11:16Z to ~11:26:51Z; then TERMINATING with BOOTSTRAP_FAILURE:
"On the master instance (i-09fd40361993f58b5), application provisioning failed" (ErrorDetails null;
ReadyDateTime none); TERMINATED_WITH_ERRORS 11:37:52Z; all 3 EC2 instances terminated.
Steps none; output none; counters none; NormalizedInstanceHours 0.
Runner describe path now works (script saw state=TERMINATING; ListInstanceGroups fix works).
CloudTrail 11:09-11:33Z errorCode events: none explains the bootstrap failure (4 x kms:GenerateDataKey
AccessDenied by scholarchain-dev-ecs-execution on the KMS key, ~5.5-min cycle, unrelated ECS defect;
2 x routine EMR DescribeInstances probes; 2 not broken out). EMR log prefix logs/emr/j-078537128NBRSDAMG11E/
empty: no node, provisioning, or bootstrap logs reached S3.
Ruled out (read-only): subnet route 0.0.0.0/0 to the NAT plus S3 and DynamoDB gateway endpoints; S3
gateway endpoint policy open. Undiagnosed candidates: instance profile S3/KMS access to the logs and
artifacts buckets; EMR SG rules for a private subnet; reachability of regional EMR/STS endpoints.
VPC inventory before/after: identical (9 SGs, 6 endpoints); EMR created nothing outside Terraform.
Record reports/deployments/phase-15/A-hadoop-attempt4.record (status=FAILED-CLUSTER-UNVERIFIED; the
script polled while TERMINATING); evidence reports/deployments/phase-15/A-hadoop-attempt4-evidence/
(8 describe-cluster snapshots, instances, empty steps, execution and history, CloudTrail errorCode
events, alarms, VPC inventories, SHA256SUMS). Exact account grep: 0.
Alarm scholarchain-dev-pipeline-failed in ALARM from 11:31:45Z.
Cost (estimated): ~1.33 instance-hours, about USD 0.26-0.32; Phase 15 A total about USD 0.32 of 2.00.
```

## Orchestrator notes

- Four cluster-creation failures, each a different infrastructure cause; fixes 1-3 held (AddTags grant; EMR cleanup service-linked role; v2 managed-policy request tag) and the runner describe fix holds.
- Orchestrator read-only check after the run: ECS service scholarchain-dev-api desired 1, running 1, steady state; scholarchain-dev-worker desired 0. The ECS KMS denial does not take down the fixture-mode API; routed as a low-priority infra-engineer item.
- Per the human's hard cutoff, the Experiment A hadoop stage is reported BLOCKED (bootstrap failure undiagnosed). Spark part-a and part-b, F1, and B depend on a working cluster and are not run.
