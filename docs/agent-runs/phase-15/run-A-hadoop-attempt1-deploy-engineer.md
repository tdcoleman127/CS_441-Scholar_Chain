# Phase 15, Experiment A hadoop stage, attempt 1: deploy-engineer reports (condensed)

Assembled by the orchestrator from deploy-engineer's final reports, 2026-11-25. Account ID redacted. Both outcomes are negative results kept in the record (CLAUDE.md law 7).

## Try 1: refused by the clean-tree gate (no execution)

```text
STATUS: BLOCKED-ON (human)
scripts/run-bounded-pipeline.sh dev exited 3 at STEP 1: "DIRTY  M docs/agent-runs/phase-15/human-gate.md".
The uncommitted edit changed "Applied by the human outside Claude" to "Applied by me Claude". The human
confirmed it was a wording slip (the human applied plan b3440cb7) and restored the committed text with
git checkout. No execution, no cluster, no cost, no record written.
Orchestrator decision recorded here: SCHOLARCHAIN_RUN_ID is left for the script to generate;
experiment-engineer fills the manifest's pipeline_run_id and metric window after the run.
```

## Try 2: execution FAILED at CreateCluster (IAM)

```text
STATUS: FAILED
Run ID: run:v1:7d799915b8ff67118c1bbecdde4b59005cb2a5b11a33e319efa5b1dcd9106767
Execution: dev-hadoop-c646e9f99e36-7d799915b8ff6711, 2026-11-25 22:30:58.357Z to 22:30:58.765Z, FAILED
git_sha = jar_git_sha = c646e9f99e36c912814fe7d4229247be2bedbf10; profile default; input set sample-v1;
snapshot sample-manifest-v1. Script exit 4. Preflight steps 0-5 OK (7 inputs found, output prefix empty).
Root error (TaskFailed event 7): scholarchain-dev-step-functions is not authorized to perform
elasticmapreduce:AddTags on cluster/* (AccessDeniedException, request 5ec5df53-631d-465a-bfbd-1acb00a7a14a).
Path: ValidateInput, CreateCluster (TaskFailed), FindStartingCluster ([]), TerminateStartingCluster (0),
ClusterFailed, ExecutionFailed (ClusterCreationFailed).
No cluster created (verified: list-clusters created-after 22:00Z and active both empty); no step ran; no
output written; cost about USD 0.00 (estimated).
Alarm scholarchain-dev-pipeline-failed went to ALARM at 22:31:45Z (expected for this execution).
Evidence: reports/deployments/phase-15/A-hadoop-attempt1-evidence/ (execution description and history,
cluster lists, alarms, SHA256SUMS; account redacted).
Defect found: the script's record reports/deployments/phase-15/A-hadoop-attempt1.record contains the
account ID as a fake step ID ("steps=s-<12 digits>"): extract_step_ids at run-bounded-pipeline.sh:860
(grep -oE 's-[A-Z0-9]{8,24}') matched inside the samples bucket name. Not committed.
Routed: IAM fix (AddTags and any other createCluster.sync permissions) and the step-ID fix to
infra-engineer; security change, human approves at plan sign-off. Rerun as attempt2 with a new record path.
```
