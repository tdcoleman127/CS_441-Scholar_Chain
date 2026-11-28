# Phase 15 agent report: index and outcome

Assembled by the orchestrator, 2026-11-27 (UTC). Work order: docs/agent-runs/phase-15/prompt.md (option A: runtime stays in fixture mode; run the bounded DBLP pipeline on EMR). Human decisions and plan approvals: human-gate.md (human-owned).

## Outcome

| Experiment | Status | Evidence |
|---|---|---|
| A hadoop on EMR | COMPLETED on attempt 5 (attempts 1-4 FAILED on four distinct infrastructure causes, each repaired) | run-A-hadoop-attempt{1..5}-deploy-engineer.md; reports/deployments/phase-15/A-hadoop-attempt*.record and -evidence/ |
| Entity resolution (human, off-cluster) | COMPLETED: 968 candidates, accepted 20, rejected 431, unresolved 517 | run-A-hadoop-attempt5-deploy-engineer.md, "Human ER step" |
| A Spark part-a and part-b on EMR | BLOCKED: EMR 7.14 Spark is Scala 2.12; the Scala 3 jar fails with NoSuchMethodError | run-F1-spark-deploy-engineer.md |
| A Spark part-a and part-b, local mode (human, off-cluster) | COMPLETED: 285 coauthor edges, all invariants pass | local-spark-spark-engineer.md; local-spark-results.md |
| F1 invalid config on EMR | Failed safely (step FAILED, no output, cluster terminated); intended config-validation cause NOT OBSERVED | run-F1-spark-deploy-engineer.md |
| B hadoop burst on EMR | COMPLETED: managed scaling core 2 -> 3 -> 2; counters identical to A | run-B-burst-deploy-engineer.md |
| D query load (human-run, fixture API) | COMPLETED at 1, 5, 10 clients: 2xx plateau at the 2 req/s limit, 0 5xx, all 2xx ANSWERED | experiments/phase-15/results-summary.md section D; experiments/results/p15-d-query-load-c*/ |
| Not run | F0, F2, B0, C, E, E9 (real DBLP extract) | experiments/phase-15/results-summary.md |

Estimated spend: A about USD 0.45, F about 0.09, B about 0.52, NAT about 1.30 (on 2026-11-26T01:58:55Z, off at the plan 6 apply on 2026-11-27); D not measured (cents). Total about 2.35 of the 8.00 bound.

## Records

- Readiness and design: readiness-infra-engineer.md, design-experiment-engineer.md, part-b-infra-engineer.md, spark-engineer.md.
- Infrastructure plans 1-7 (approved and applied by the human; plan 6 partial apply, plan 7 no changes): plan-infra-engineer.md.
- Repairs after failed runs: repair-04-infra-engineer.md (EMR v2 managed-policy tag; runner describe actions), repair-05-infra-engineer.md (EMR node security-group egress). Earlier repairs are in review-05 to review-07 and the attempt reports.
- Runs: run-A-hadoop-attempt1..5, run-F1-spark, run-B-burst (deploy-engineer); local-spark-results.md (human).
- Closing: closing-experiment-engineer.md (D load generator, manifests filled after the runs from the records).
- Reviews: review-01 to review-11 (code-reviewer). Final verdicts: review-09 APPROVE (repair 5), review-11 APPROVE (D generator and manifests).

## Open items carried forward

- Phase 16 graph-correctness check: local Spark graph shape differs from spark-engineer's hedged derivation (researchersWithMetrics 33 vs 32, components 4 vs 3, singletonResearchers 1 vs 0, largestComponentFraction 0.727 vs 0.75); recorded as observed in local-spark-results.md and results-summary.md, not adjusted.
- Spark on EMR: Scala 3 versus EMR Scala 2.12 (build or platform decision; build.sbt lines 13-17).
- NAT toggle ordering: create_before_destroy proposal for aws_route_table.data (plan-infra-engineer.md, plan 7).
- ECS execution role kms:GenerateDataKey AccessDenied every ~5.5 min (run-A-hadoop-attempt4 report); API healthy.
- Data scale: synthetic sample only (7 publications, 285 edges); the 10,000-vector requirement is not met in fixture mode.
- No ECS task-count evidence for D (Container Insights off).

## Extension (2026-11-27 to 2026-11-28): full A-F coverage on real DBLP data

Approved in human-gate.md (extension, plan 8, repair 6). Sections above describe the original Phase 15 state; the
rows below supersede the BLOCKED and "Not run" rows where they overlap.

| Experiment | Status | Evidence |
|---|---|---|
| A-real hadoop on EMR (dblp-real-10k, 9520 works) | COMPLETED: 215511 candidates, counters as expected | run-A-real-hadoop-deploy-engineer.md |
| ER on real candidates (human, off-cluster) | COMPLETED: accepted 30500, conflict 1603, rejected 25881, unresolved 157527 | run-A-real-hadoop-deploy-engineer.md |
| A-real Spark part-a on EMR (Scala 2.13 bootstrap) | COMPLETED: 23150 researchers, 36594 edges, 5209 components | ext-record-real-results-experiment-engineer.md; experiments/phase-15/results-summary.md |
| A-real Spark part-b on EMR | Attempt 1 FAILED (k-core cap 20); repair 6 (cap 200, review 16); attempt 2 COMPLETED: k-core 44 rounds, max coreness 12, 7233 communities, 15 invariants pass; 4/4 path pairs endpoint-missing | run-A-real-partb-B-real-attempt2-deploy-engineer.md |
| B-real hadoop burst on EMR | Attempt 1 FAILED (job-5 AM exit 154 during resize, scale-out observed); attempt 2 COMPLETED: scale-out 2->3 and scale-in 3->2, counters identical to A-real | run-A-real-partb-B-real-attempt2-deploy-engineer.md; plots/b-timeline-real-attempt2 |
| F1 rerun (scala213) | Failed safely on the ConfigLoader path (missing schema version); graph.* key rejection NOT_OBSERVED | results-summary.md |
| D at 3 clients | COMPLETED (2xx 2.000 rps) | experiments/results/p15-d-query-load-c3/ |
| F3 idempotency, F3b after restart, F4 task-stop recovery | F3 COMPLETED; F3b attempt 1 FAILED (key unset), attempt 2 ALL_MATCH (key store is per task); F4 recovery 41.1 s, downtime 38.0 s | results-summary.md section F |
| C, live E, F5 | NOT RUN (aws runtime mode not built; documented) | results-summary.md; ext-plan8 PART 0 |

Estimated extension spend: about USD 2.7 (experiment-engineer, itemized from evidence) to 4.0 (orchestrator running
figure), within the USD 12 bound. Reviews: review-12 to review-17; review-17 APPROVE (closing, 4 minor, fixed in the
closing change set except where noted).

Carried forward:
- NAT stays on until the Phase 16 part-b rerun (human decision); the review-16 comment minor goes into that NAT-off
  plan cycle to avoid a jar rebuild now.
- Phase 16 first: real-data path-pairs file (spark-engineer), then a part-b rerun (about USD 0.12).
- Phase 17: cleanup of partial curated directories run-v1-75e02c42 (part-b #1) and run-v1-6646ad4e (B-real #1).
- ECS execution-role kms:GenerateDataKey denial; review-15 non-blocking notes; optional F1 schema-version config.
