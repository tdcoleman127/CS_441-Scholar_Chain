# Phase 17 step 2: final plan, inventory before cleanup, cleanup rehearsal: infra-engineer report (condensed)

Assembled by the orchestrator from infra-engineer's final report, 2026-11-29 (UTC). Account ID redacted.

```text
STATUS: COMPLETE (no repository files changed by the agent; AWS reads only; cleanup.sh and terraform destroy not run)
Final plan: scripts/plan.sh dev at HEAD 1a16559, clean tree under infra/terraform, S3 backend: fmt -check OK;
validate "Success! The configuration is valid."; "No changes. Your infrastructure matches the configuration."
Plan file dev-1a165591d679-20261129T060416Z.tfplan, sha256 abca61af00f11ce6bbf5227bb7692eae33a8196f47c30c4217d38dbadd3cee86
(0 add / 0 change / 0 destroy / 0 replace; no IAM, security or stateful actions).
Security scan: checkov/tfsec/trivy not on PATH, not run. Newest scan evidence Phase 12 (repair-01/repair-04:
552 passed, 0 failed, 46 skipped via uvx); stale, since Phase 15 changed Terraform (dd11929..a49e676).

Inventory before cleanup: docs/agent-runs/phase-17/inventory-before-cleanup-dev.txt
(sha256 5dc18353340082ad2e338fa1080a57b0c580d80d3fedef114b71f631ace8beee; copied byte for byte by the orchestrator,
hash re-checked; no 12-digit number). Summary:
EMR 0 active (14 terminated); ECS 1 cluster, 2 services, 1 task (api 1/1, worker 0/0); ALB 1 (internet-facing);
network 1 VPC, 6 subnets, 1 IGW, 6 endpoints (s3, dynamodb gateway; ecr.api, ecr.dkr, logs, secretsmanager interface),
0 NAT, 8 SGs; Neptune 0 (enable_neptune off); DynamoDB 5 tables (deletion protection on); S3 Vectors 1 bucket,
5 indexes; OpenSearch 0 (not implemented); ECR 1 repo, 6 manifests (2 tagged ef95a6b5, 0c827107); S3 5 project
buckets (raw 0, samples 8 / 4.9 MB, curated 1,156 / 1.80 GB, artifacts 22 / 584 MB, logs 13,225 / 58.8 MB) +
1 stray; Terraform state bucket (prevent_destroy); KMS alias/scholarchain-dev-data enabled; 1 secret
(scholarchain/dev/api-key-digests), not scheduled for deletion.

Cleanup rehearsal: cleanup.sh default "list" mode is read-only (exits 0, "nothing deleted"); --execute deletes only
non-Terraform resources (running executions, active EMR clusters, ECS task-definition revisions), never S3 objects or
reports; refuses inside Claude, with the read-only profile, or while deletion protection is on; typed confirmation.
The printed terraform destroy step with data_cleanup_mode=true would force-destroy all bucket versions; only comments
guard grading evidence. Human dry run (outside Claude):
  AWS_PROFILE=scholarchain-readonly AWS_REGION=us-east-1 bash scripts/cleanup.sh dev 2>&1 | tee cleanup-dryrun-dev.log
Optional destroy preview (read-only, no -out): terraform plan -destroy -lock=false -input=false -no-color -var-file=dev.tfvars

Risks: (1) stray bucket scholarchain-ro-test-12345 (empty, untagged, not in Terraform, created 2026-11-09; matches the
IAM write test in phase-00-09-review.md); creator not determined; not removed by cleanup.sh or destroy. (2) cleanup.sh
inventory omits ALB/networking, KMS, secrets, state bucket, OpenSearch, the stray bucket, and counts at most 1,000 S3
objects; the inventory file covers them. (3) security scan evidence predates Phase 15.
Cost-bearing now: ALB, 4 interface endpoints across 2 AZs, 1 Fargate api task, ~2.4 GB S3.
```

## Security scan rerun (follow-up)

```text
Command (repo root): PYTHONUTF8=1 timeout 900 uvx --python 3.12 --from checkov python -m checkov.main
  -d infra/terraform --framework terraform --compact   -> exit 0; checkov 3.4.11 (Phase 12 version not recorded)
Result: "Passed checks: 594, Failed checks: 0, Skipped checks: 48" (Phase 12: 552 / 0 / 46).
0 "FAILED for resource" lines; 48 "SKIPPED for resource". Inline #checkov:skip comments: 49 (Phase 12: 48); the new
one is CKV_AWS_382 (EMR SG all egress, Phase 15 ba84596, reviewed in review 9). One comment does not yield a counted
skip (not identified). --framework terraform added so the secrets scanner does not open the bootstrap state or saved
plan files (no-state rule); Phase 12 totals may have included other frameworks, so the comparison is close, not exact.
Raw output: docs/agent-runs/phase-17/checkov-phase17.txt (3,157 lines, ANSI colour codes;
sha256 db27afbc82d2eb8cb8b815b7e3d7360df13916315ce1a02cc5acd63b4a3e4115, copied byte for byte by the orchestrator,
hash re-checked; no 12-digit numbers, no tfstate mention).
```
