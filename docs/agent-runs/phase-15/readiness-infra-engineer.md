# Phase 15, Step 1: infra-engineer readiness report (condensed)

Assembled by the orchestrator from infra-engineer's final report, 2026-11-24. Account ID redacted. Read-only; no plan, no apply, no file edits.

```text
STATUS: BLOCKED-ON (partial: the hadoop stage and Experiment F need only human steps; Experiment B
and the Spark stages are blocked)
OWNER: infra-engineer

Observed AWS state (read-only, scholarchain-readonly):
- State machine scholarchain-dev-pipeline ACTIVE; definition has no ManagedScalingPolicy;
  no executions ever; no EMR cluster ever created.
- Buckets artifacts, samples, curated (bounded-smoke/) are empty.
- No scholarchain-dev-pipeline-runner role (created only when pipeline_runner_principal_arns is set).

Needed for a bounded hadoop-stage run (scripts/run-bounded-pipeline.sh):
- runner role (tfvars pipeline_runner_principal_arns, plan, human apply) and a runner profile;
- clean tree; hadoop jar packaged at HEAD (scripts/package.sh --skip-image) and uploaded by the human
  to artifacts/hadoop/<HEAD sha>/; the 7 sample files uploaded by the human to the samples bucket
  (DBLP plus openalex, crossref, opencitations, arxiv);
- deploy-engineer runs the script; the human answers its ask prompt. Exit codes 0/2/3/4/5.
- The script writes no invariants.json or counts.json; counters come from step stdout.

Data caveat: datasets/samples are synthetic CC0 records in each source's real wire format
(dataset-manifest.yaml sample_policy). A run over real DBLP records needs a new bounded-real input
tier (dataset-engineer extract plus a script change).

Blockers:
- D1 (infra-engineer defect): workflow/main.tf:96-99 ComputeLimits add the primary node
  (Min = 1 + count, Max = 1 + max); AWS docs: limits apply only to core and task nodes.
- D2 (network): no NAT; AWS docs say the managed-scaling metrics collector must reach a public
  endpoint. Unverified on this VPC. Option: enable_nat_gateway toggle (default false), about
  USD 0.045/h + 0.045/GB (estimated).
- D3 (load): KB-sized inputs and fixed reducers=2 / maxExecutors=4 / shuffle partitions=4, so no
  pending YARN work; cluster terminates right after the last step, so no idle window for scale-in.
  Option: opt-in burst profile (more reducers, capped, recorded) plus a bounded sleep step.
- emr_core_max_instance_count = 4 is rejected by validation (1..3 in dev, variables.tf:243).
- Spark stages: no committed EMR Spark .conf with graph.* keys (SCHOLARCHAIN_SPARK_CONFIG_URI) and no
  path-pairs file (SCHOLARCHAIN_SPARK_PATH_PAIRS_URI). ResolveMain (ER) must be run by the human
  (agents cannot run sbt runMain).

Experiment F (no change needed): run the hadoop stage with the Spark jar as the hadoop jar URI;
expected ClassNotFoundException, Catch, TerminateClusterAfterFailure, exit 4, FAILED record.

Expected next plan: 2 add (pipeline_runner role and policy); plus 1 in-place change to the state
machine if managed scaling is enabled; 0 destroy; no runtime change.

Cost (estimated from public prices, not verified): m5.xlarge about USD 0.24/h per node with EMR;
hadoop run about 0.40; F about 0.20; B about 1.00 (plus NAT if approved); Phase 15 under USD 3.
```
