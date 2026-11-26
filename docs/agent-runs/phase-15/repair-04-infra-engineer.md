# Phase 15 repair 4: infra-engineer (EMR v2 managed-policy tag; runner describe actions)

Assembled by the orchestrator from infra-engineer's final report, 2026-11-26 (UTC). Account ID redacted.

```text
STATUS: COMPLETE (no plan: tree dirty; no apply; no commit)

Diagnosis (read-only CloudTrail, us-east-1, 2026-11-26T03:00:30Z-03:02:30Z):
5 x ec2:RunInstances by assumed-role/scholarchain-dev-emr-service/CCSSession (invokedBy
elasticmapreduce.amazonaws.com) at 03:01:08-03:01:42Z, errorCode Client.UnauthorizedOperation:
"not authorized to perform: ec2:RunInstances on resource: arn:aws:ec2:us-east-1:<acct>:instance/*
because no identity-based policy allows the ec2:RunInstances action".
tagSpecificationSet (instance, network-interface, volume): 5 scholarchain:* tags plus
aws:elasticmapreduce:job-flow-id and instance-group-role; NO for-use-with-amazon-emr-managed-policies.
AmazonEMRServicePolicy_v2 statement CreateEMRTaggedInstancesAndVolumes (and
CreateNetworkInterfaceNeededForPrivateSubnet) require aws:RequestTag/for-use-with-amazon-emr-managed-policies
= "true"; EMR propagates the cluster tag to instances, ENIs, volumes, launch templates.
1 x elasticmapreduce:ListInstanceGroups AccessDenied at 03:02:10Z (runner's describe-cluster).
Checked fine: data subnet and 3 EMR SGs carry the tag; VPC does NOT; PassRole for the instance role
correct; EBS encryption by default off (no KMS need); no security configuration or launch template.
Sources: EMR Management Guide emr-iam-role.html; emr-managed-iam-policies.html ("Tagging resources to
use managed policies"; VPCs must be tagged); emr-fine-grained-cluster-access.html.

Fix:
1. modules/workflow/main.tf: emr_cluster_tags = merge(required_tags, {for-use-with-amazon-emr-managed-policies
   = "true"}); CreateCluster Tags built from it. Not an IAM change.
2. modules/network/main.tf: aws_vpc.this tags gain the tag (in place).
3. modules/iam/main.tf runner InspectOwnClusters: + elasticmapreduce:ListInstanceGroups,
   + elasticmapreduce:ListBootstrapActions (cluster/*, ResourceTag scholarchain:environment = dev, unchanged).
4. Deferred minors: review-07 tftest tautology (count from the resource); review-06 stale comments
   (run-bounded-pipeline.sh:868, check.sh:501); review-02 wording ("plan-only, no state").
New tests: emr_v2_tags.tftest.hcl (2), pipeline_runner_iam.tftest.hcl (1).
Validation: check.sh --skip-sbt gates 0-7, 9 OK (exit 3 INCOMPLETE only for skipped sbt); gate 3b 71/0;
validate-datasets 361; terraform test 20 passed, 0 failed.
Expected plan: 0 add / 3 change in place / 0 destroy (state machine, VPC tags, runner policy).
Risks: with the VPC tagged, the v2 policy lets EMR create an "emr-service-vpce" interface endpoint or
EMR-tagged SGs outside Terraform (endpoint about USD 0.01/h per AZ, estimate); read-only check after
attempt 4. Jars must be rebuilt at the new HEAD (infra and scripts change).
```
