# Phase 15 extension review round 14: code-reviewer (Track 1: plots, probes, manifests)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-27 (UTC).

VERDICT: REQUEST_CHANGES (1 MAJOR, 7 MINOR; all routed to experiment-engineer; finding 8 resolved by making --check CR-tolerant instead of a build-engineer .gitattributes change)

| # | Sev | Where | Finding |
|---|---|---|---|
| 1 | MAJOR | A-baseline/plan.yaml:99-103; F-failure/plan.yaml:115; spark-part-a/b-real and f1-rerun manifests | Shared A_real configuration tells Spark stages to set INPUT_SET (refused for Spark stages, run-bounded-pipeline.sh:375-376); the likely workaround leaves SNAPSHOT_ID at its default sample-manifest-v1 (:431), mislabelling a real-data record (:856; law 3). SPARK_DIST_URI (required for scala213, :388-389) is not named. Fix: separate Spark-stage configuration with SNAPSHOT_ID=dblp-2026-10-03-tcs-v1 and SPARK_DIST_URI. |
| 2 | MINOR | results-summary.md:53, :244, :246, :261; plan.yaml:128, :139; F-failure/plan.yaml:95, :164-177 | Text still promises aws mode and F5; no C or live E row citing infra-engineer's inventory. |
| 3 | MINOR | idempotency-probe.sh:174-228, :355-356 | Transport failure (status 000) reported as DIFFERS; should be INCOMPLETE, with a self-test. |
| 4 | MINOR | f-idempotency manifests | Fixed key p15-f-idem-k1 with 24 h TTL: a rerun can never start fresh; no rerun rule. |
| 5 | MINOR | recovery-probe.sh:57, :589-592 | Worst case about 787 s exceeds the manifest's 780 s; the margin ignores pre-poll and final ECS calls. |
| 6 | MINOR | recovery-probe.sh:140 | Account redaction only rewrites ":<12 digits>:"; ECR host and bucket contexts not covered in sealed ecs-tasks.txt and ecs-events files. |
| 7 | MINOR | results-summary.md:252; D-query-load/plan.yaml:40; F-failure/plan.yaml:163 | Claims rest on human command blocks that are not in the repository. |
| 8 | MINOR | make-plots.sh:47; .gitattributes | Byte comparison fails on a CRLF checkout (core.autocrlf=true). |

Sound: API key handling in idempotency-probe matches query-load.sh; neither probe writes to AWS; --summarize deterministic; F3 citations hold; derive_plots writes only to its output dir; lower-bound labelling honest; D and B plot values match the raw data (UTC conversion correct); c3 and F manifests parse under run-experiment.sh; templates use dblp-real-10k and dblp-2026-10-03-tcs-v1; ownership clean; 12-digit grep clean.
Observed: bash -n on 4 scripts; values recomputed by hand (49 and 65 check counts; recovery fixture expected values). Not observed (fence): self-tests, make-plots --check, validate-manifest.sh.
Risks: recovery timing relative to stoppingAt can be negative (ALB deregistration delay 15 s); client_downtime ends at the first 200 (disclosed); --check reports NOT-REPRODUCED after c3 by design.
