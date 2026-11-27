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
