# Phase 15 review round 2: code-reviewer (infra-engineer repairs F1-F3)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-25. Scope: infra/terraform/** and scripts/** only (modules/spark/** reviewed separately).

VERDICT: APPROVE (1 MINOR, non-blocking)

| Round-1 finding | Status | Evidence |
|---|---|---|
| F1 MAJOR record overwrite | FIXED | step-0 pre-check run-bounded-pipeline.sh:409-414 before any AWS call; pg_record_target_ok refuses files, directories, and dangling symlinks (pipeline-gates.sh:354-356); record built in WORK_DIR and written with noclobber (O_EXCL) via pg_write_new_file (:359-364); RECORD-FAIL plus full RECORD-CONTENT on refusal (:826-831); 5 tests check.sh:486-499 |
| F2 MINOR non-canonical keys | FIXED | pg_key_is_canonical (pipeline-gates.sh:177-185) called at :233; tests check.sh:440-445 would fail without it |
| F3a CreateCluster limits test | FIXED | output state_machine_definition (workflow/main.tf:418); workflow_scaling.tftest.hcl:81-131 decodes the definition: Instances, Min 2, Max 3, MaxOnDemand 3, MaxCore 3, exactly 5 keys, InstanceGroups [1,2], no policy at fixed size |
| F3b data-only NAT routing test | FIXED | output route_wiring (network/outputs.tf:30-39); network_nat.tftest.hcl:127-172; command = apply runs only against mock_provider "aws" (the only provider), mock ARNs with account 000000000000 |
| F3c script wiring tests | FIXED | five library functions (pipeline-gates.sh:299-346) used at run-bounded-pipeline.sh:347, 590-593, 642, 728; 14 tests check.sh:451-483 |

New finding: MINOR, documentation only: "plan-only, no state" comments in workflow_scaling.tftest.hcl:2, network_nat.tftest.hcl:3, check.sh:24-25 and :578-579 are now inaccurate (four runs use mocked apply). Owner infra-engineer, on next touch.

No new problems: no resource argument changed; state_machine_definition is a module output only (not a root output); no secrets; ownership clean.

Observed by the reviewer: bash -n clean on three scripts; terraform fmt -check clean; 56 pg_expect cases counted (tree 8, jar 10, profile 3, input set 12, F2 4, F3c 14, F1 5). Not observed (outside the fence): terraform validate, terraform test 13/0, check.sh gate 3b 56/0 (owner-reported).

Risks: experiment plans use fixed record paths, so a retry needs a new record name (intended fail-closed); a failed mocked destroy could leave errored_test.tfstate in envs/dev.
