# Phase 15 repair 5: infra-engineer (EMR primary and core security-group egress)

Assembled by the orchestrator from infra-engineer's final report, 2026-11-26 (UTC). Account ID redacted. The human chose option A (one more attempt after the attempt-4 cutoff) once the orchestrator showed the cause from the attempt-4 evidence.

```text
STATUS: COMPLETE (one evidence gap: live NACL and VPC DNS checks not run, SSO token expired)

Cause (orchestrator, from reports/deployments/phase-15/A-hadoop-attempt4-evidence/after-security-groups.json):
scholarchain-dev-emr-primary and scholarchain-dev-emr-core had OUTBOUND NONE. aws_security_group strips
AWS's default allow-all egress; modules/network/main.tf defined no egress for the EMR node groups
(workload_to_s3, _dynamodb, _endpoints iterate api and worker only). EMR "creates any missing inbound
rules" only. Nodes could not reach S3 (EMR application repository, log push), the EMR control plane via
the NAT, or each other on new connections: provisioning hung, BOOTSTRAP_FAILURE, empty log prefix.

Fix: modules/network/main.tf aws_vpc_security_group_egress_rule.emr_nodes_all for emr_primary and
emr_core: ip_protocol -1, cidr 0.0.0.0/0 (egress only; private subnets, no public IPs, NAT or gateway
endpoints). Checkov CKV_AWS_382 skip justified inline. Service-access group unchanged (9443 in from
primary, 8443 out to primary and core, sufficient for EMR 7.x).
Source: EMR Management Guide, "Working with Amazon EMR-managed security groups"
(emr-man-sec-groups.html): private-subnet primary and core default outbound "All traffic | 0.0.0.0/0";
fallback rules "not added when you use a custom managed security group".
Also: review-08 MINOR comments fixed (iam/main.tf AmazonEMRServicePolicy_v2 comment;
network/variables.tf emr_managed_policy_tag description). Output emr_node_egress (module-level).
Extra checks (from code; live calls failed on expired SSO): no custom NACL (VPC default allow-all);
enable_dns_support and enable_dns_hostnames true (plan 4 showed no drift); instance profile writes
logs/emr/* (logs bucket SSE-S3, no KMS needed), kms:Decrypt and GenerateDataKey via S3 on the project
key for SSE-KMS buckets, reads EMR system repos; no IAM gap; no EMR-created VPC endpoint.
Tests: emr_v2_tags gains emr_node_groups_have_all_traffic_egress; terraform test 21 passed, 0 failed;
check.sh --skip-sbt gates 0-7, 9 OK (gate 3b 71/0; validate-datasets 361).
Expected plan: 2 add / 0 change / 0 destroy (emr_nodes_all["emr_primary"], ["emr_core"]).
Separate item (not touched): scholarchain-dev-ecs-execution kms:GenerateDataKey AccessDenied.
```

## Orchestrator live re-checks (read-only, scholarchain-readonly, after the human renewed SSO)

- EMR data subnet subnet-01edde550704eefd1 NACL acl-0259da6f1a6ee34ef (IsDefault true): ingress and egress rule 100 allow all (-1, 0.0.0.0/0), rule 32767 deny all. No restriction.
- VPC vpc-0885632b4f2552bf4: enableDnsHostnames True; enableDnsSupport True.
- The evidence gap in infra-engineer's report is closed.
