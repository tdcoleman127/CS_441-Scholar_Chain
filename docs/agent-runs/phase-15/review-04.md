# Phase 15 review round 4: code-reviewer (experiments/phase-15 repairs)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-25. Scope: experiments/phase-15/** against round-3 findings F-1 to F-4.

VERDICT: APPROVE (1 MINOR, non-blocking)

- F-1 FIXED: B-burst/plan.yaml:38 PROFILE=burst (accepted by pg_profile_values); :39 unsets INPUT_SET and SNAPSHOT_ID, so sample-v1 and sample-manifest-v1 apply and match manifest-hadoop-burst.json:15; :44 matches the script's PROFILE marker (24/8/48/600); 3 steps within the limit of 6; cooldown 600 s under the 3600 s step timeout; real-DBLP run as a separate manifest consistent with the snapshot-mismatch refusal; NAT window in 7 steps.
- F-2 FIXED: invalid conf under artifacts/experiments/phase-15/f1/ (readable prefix, iam/main.tf); ends in .conf; PartA exits 2 at PartA.scala:1239 before SparkSession (:1246), so F1 passes preflight and fails as a step.
- F-3 FIXED: approval recorded; core max 3; profile constants and ComputeLimits match; ResolveMain run by the human; S1 relaxation stated accurately; attemptN record paths; spark-part-b block has all four required variables; Spark files under artifacts/spark-conf/<git sha>/.
- F-4 FIXED: A 0.67 + 0.67 + 0.66 = 2.00; D 0.17 + 0.17 + 0.16 = 0.50; no new keys.

Validation: 11 JSON files parse; all manifest keys and kinds allowed by run-experiment.sh; descriptions under 300 characters; costs within (0, 25]; FILL placeholders intended; no account ID, ARN with account, real bucket name, key, or secret.

New finding, MINOR (experiment-engineer): supplemental read-only outputs go to experiments/phase-15/<exp>/raw-supplement/, which the clean-tree gate does not tolerate; writing them between pipeline runs makes the next run exit 3 at step 1 (no AWS call, no cost) until they are committed. Write supplements after the last run of a sequence, or commit them first (an experiments/**-only commit keeps the jar valid).

Risks: the S3 copies of the Spark config files are tied to a commit only by the <git sha> in the key; the F1 invalid config stays in the artifacts bucket after the run (human decision).
