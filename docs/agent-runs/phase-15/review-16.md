# Phase 15 extension review round 16: code-reviewer (commit ce6209f, repair 6)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-28 (UTC).

VERDICT: APPROVE (1 MINOR, non-blocking; deferred)

- Single constant (run-bounded-pipeline.sh:176), no profile override, used only as --kcore-max-rounds (:776) and in the record line (:880). Part A and hadoop unaffected.
- KCore.run (GraphAlgorithms.scala:103-123): one round per removal wave or k jump; bounded (throws at maxRounds); under the 3600 s state-machine step timeout. 200 is a reasonable heuristic, not a proof.
- PartB.configFingerprint (PartB.scala:104) hashes kcoreMaxRounds: attempt 2 gets a new run ID, no collision with the partial attempt-1 directory.
- Test `grep -cx 'readonly SPARK_KCORE_MAX_ROUNDS=200'` fails on revert (real); the wiring assertion passes for any value (acceptable).
- MINOR (infra-engineer, deferred): the comment at :170-175 implies 2 x 163 = 326 rounds while setting 200; reword to state the real assumption (degeneracy well below 100). Behaviour unaffected.
- Operational note (pre-existing): the runner's polling deadline STEP_TIMEOUT_SECONDS defaults to 1800 (:152, :443, :956); set SCHOLARCHAIN_PIPELINE_STEP_TIMEOUT_SECONDS=3600 for the part-b rerun so the script does not report TIMEOUT while the execution continues.
- Observed: bash -n on both scripts. Not observed (fence): check.sh gate 3b (owner: pass=92), sbt, terraform test.
