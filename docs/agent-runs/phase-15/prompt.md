# Phase 15 work order (recorded by the orchestrator from the human architect's instruction, 2026-11-24)

Human instruction, verbatim: "A, start Phase 15. Keep the runtime in fixture mode. Run the DBLP pipeline on EMR, during agent work, please give short reports approximately every 30 min that summarize current progress and highlight any human tasks to complete with step-by-step's listed."

Option A, as presented to the human before the decision:
- Keep the deployed runtime in fixture mode (runtime_mode = "fixture"; the aws-mode gaps found in Phase 14 are documented as limitations, not fixed in this phase).
- Run the real bounded DBLP pipeline on EMR (Hadoop, then entity resolution, then Spark Part A and Part B) through scripts/run-bounded-pipeline.sh, operated by deploy-engineer.
- Raise emr_core_max_instance_count above emr_core_instance_count so EMR managed scaling can show one scale-out and one scale-in event (Experiment B).
- One safe failure-and-recovery run (Experiment F).
- Optional, if time allows: a small query-load run against the live fixture API (Experiment D at low concurrency).
- Experiments C (embedding backlog) and E (retrieval modes) are reduced or recorded as not run, with the reason.

Specification: docs/project-description.md "Phase 15: run the data pipeline and elasticity experiments" (rules: committed manifest per experiment, immutable raw metrics, reproducible derived tables, commit SHA, dataset snapshot, configuration, limits, start and end time, Region, run IDs, failed runs kept).

Deadline context: submission due 2026-11-25 23:00 CST.
