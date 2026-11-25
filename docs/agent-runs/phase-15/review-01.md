# Phase 15 review round 1: code-reviewer (infra-engineer Step 2 diff)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-25. Scope: infra/terraform and scripts changes for D1, D2, D3, S1, item 5 (docs/agent-runs/phase-15/part-b-infra-engineer.md). modules/spark and experiments/phase-15 were out of scope for this round.

VERDICT: REQUEST_CHANGES (0 CRITICAL, 1 MAJOR, 2 MINOR)

| # | Severity | Where | Finding | Owner |
|---|---|---|---|---|
| F1 | MAJOR | scripts/run-bounded-pipeline.sh:405-409, :827; scripts/lib/pipeline-gates.sh:20, 49-51 | S1 lets an uncommitted run record under reports/deployments/ stay in the tree, and the record file is truncated without an existence check, so a retry can overwrite a FAILED run's only record (law 7) | infra-engineer |
| F2 | MINOR | scripts/lib/pipeline-gates.sh:174, :216; run-bounded-pipeline.sh:583-590, 638-646 | input-set keys may contain `.` segments; the size check uses the literal key while Hadoop normalizes the path, bypassing the 512 MiB cap | infra-engineer |
| F3 | MINOR | workflow_scaling.tftest.hcl:57-76; network_nat.tftest.hcl:61-84; run-bounded-pipeline.sh:347, 730-737 | changed behaviours without a failing-if-broken test: the CreateCluster definition limits, the data-only NAT routing property, the burst cooldown wiring and manifest glob and size check | infra-engineer |

Checked and holding: D1 limits (Min = core count, Max = MaxOnDemand = MaxCore = 3, Instances, policy only when max > count); D2 count-gating, no-op network plan with NAT off, app subnets and ingress untouched, in-place association and endpoint changes, no orphan route; D3 default equals previous constants (runtime check), burst 24/8/48/600 under caps 32/16/64/900, MAX_STEPS within 6, cooldown under step timeouts; S1 renames, copies, deletions, staged additions, conflicts block, exact prefixes, -z handling, rev-parse --verify, merge-base --is-ancestor, quoted paths refused; item 5 manifest committed and unchanged from HEAD, eol=lf for *.tsv; ownership clean.

Commands observed: git diff; bash -n on three scripts (exit 0); terraform fmt -check -recursive (exit 0). terraform test, validate, and check.sh are outside the reviewer fence; the report's 33/0 and 11/0 figures were not observed (33 pg_expect calls counted).

Risks: PutManagedScalingPolicy may be needed by the Step Functions role (fails closed); with NAT on, Neptune's data subnets get the default route (no egress rules, no impact); any datasets/input-sets commit forces a jar rebuild; nothing turns the NAT off automatically.

Routing: F1-F3 to infra-engineer, then re-review.
