# Phase 15 review round 9: code-reviewer (repair 5: EMR primary and core security-group egress)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-26 (UTC).

VERDICT: APPROVE (no findings)

- Cause confirmed from live evidence: after-security-groups.json shows emr-primary and emr-core with "IpPermissionsEgress": []; EMR added inbound rules (TCP, UDP, ICMP between node groups; 8443 from service-access) and the 8443 egress on service-access, but no node-group egress.
- Wiring: workflow/main.tf:130-132 takes emr_security_group_ids; envs/dev/main.tf:267 passes module.network.security_group_ids; network/outputs.tf:82-84 maps them; attempt-4 describe-cluster used exactly the two groups emr_nodes_all targets (network/main.tf:398-408).
- No other boot blocker found: service-access rules complete for private subnets; no custom NACL; DNS attributes true; master IP 10.42.75.180 in data subnet 0; S3 and DynamoDB gateway endpoints on the data route table with open policies; endpoints SG allows 443 from the EMR groups; instance profile grants logs/emr/*, EMR repo and appinfo buckets, KMS via S3 only; LogUri matches the grant; logs bucket SSE-S3; only bucket Deny is DenyInsecureTransport; KMS key policy delegates to IAM.
- Scope acceptable: egress only, two node groups, no public IPs; CKV_AWS_382 skip justified (EMR documented default; broad rule chosen over the minimum set for the last attempt).
- Test real: emr_v2_tags.tftest.hcl:99-114 fails on deletion, narrowing, or wrong-group attachment.
- Plan impact: groups have no inline rules (no perpetual diff); expected 2 add / 0 change / 0 destroy.
- Ownership clean; no account ID; no secrets.

Observed by the reviewer: terraform fmt -check (clean); 12-digit greps (0). Not observed (fence): terraform test (owner: 21 passed), terraform validate.
Risks: egress may not be the only blocker (logs should now reach logs/emr/<cluster>/ if attempt 5 fails); optional corroboration via VPC flow-log REJECT records for 11:11-11:37Z; no tftest ties the CreateCluster SG parameters to the network outputs (pre-existing gap); 0.0.0.0/0 egress is an exception to the project description's "security groups chained by service role" and needs explicit human acknowledgement at plan sign-off. Live NACL and DNS checks were later run by the orchestrator (repair-05 report): clean.
