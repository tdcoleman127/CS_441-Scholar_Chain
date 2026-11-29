## Phase 17: produce documentation, final review, and release

Purpose:

Turn the implementation and experiments into a reproducible course submission.

Why:

A distributed system that only its authors can run is a temporary performance, not an engineering deliverable.

Use this work order:

```text
Use the documentation-engineer agent to create the complete ScholarChain documentation from verified repository state and archived experiment evidence.

Required documentation:
- README.md with student name, university email, project summary, architecture, prerequisites, exact build commands, exact local test commands, exact Terraform plan commands, deployment path, bounded data-run path, query examples, cleanup path, and known limitations.
- docs/architecture.md with build-time and runtime diagrams.
- docs/agents.md already owned by factory-engineer and referenced, not rewritten.
- docs/data-lineage.md tracing source dataset to Hadoop output, Spark output, stores, evidence, and answer.
- docs/threat-model.md covering prompt injection, data poisoning, credential exposure, over-permission, denial of service, destructive commands, and provenance tampering.
- docs/service-limits.md recording the current verified limits and Region availability used by the implementation.
- docs/runbook.md covering deployment, smoke tests, common failures, rollback, incident escalation, and cleanup.
- docs/evaluation.md with methods, raw-result pointers, tables, plots, uncertainty, and threats to validity.
- reports/final-report.md with problem, motivation, architecture, implementation, agentic workflow, experiments, results, costs, failures, lessons, and limitations.
- docs/demo-script.md for the final demonstration.
- An API specification or route reference.
- A complete deliverable index.

Rules:
- Replay commands before documenting them.
- Do not invent successful results.
- Link every result table to raw or derived evidence.
- State when an optional component was not implemented.
- Do not edit docs/agents.md or constitutional artifacts; route corrections to factory-engineer.

After documentation, use code-reviewer for a final read-only repository review and test-engineer for a final test run.
Create a release manifest containing commit SHA, image digests, Terraform plan checksum, dataset snapshots, run IDs, prompt versions, model versions, test counts, and artifact checksums.
```

Final gate:

- `sbt clean check` succeeds from a clean checkout.
- Terraform validates and the archived plan matches the deployed environment or documented final state.
- README commands have been replayed.
- The bounded pipeline can be rerun.
- Query and evidence examples work.
- Final reviewer returns APPROVE.
- Cleanup script has been rehearsed in a safe environment.
- Release manifest is complete.

Phase 17 additions (human, 2026-11-29):
- Deadline: tonight. One agent at a time. No new EMR or load runs; the bounded-pipeline rerun gate cites the Phase 16
  part-b rerun (reports/deployments/phase-16/) unless the human approves a new run.
- Carry-overs first: review-02 minor 3 (answer-capture.sh redacted flag) and the ratings sha256 in eval/raw/SHA256SUMS
  (experiment-engineer). review-01 minors stay documented as known issues.
- Final gate evidence: plan.sh at the final commit shows No changes (infra-engineer); smoke-test.sh dev with query,
  evidence and explain examples (deploy-engineer); sbt clean check from a fresh clone (test-engineer); cleanup.sh
  rehearsed in dry-run only, with the before-cleanup inventory; real cleanup waits until grading is done and the
  archive location is approved.
- Release manifest under reports/releases/ (deploy-engineer).
- The final report states plainly that the runtime ran in fixture mode: Neptune, S3 Vectors and LLM answers were not
  exercised live (aws mode not built; C, live E, F5 NOT RUN), alongside every other limitation and negative result.
- Student name and university email in the README are filled in by the human.