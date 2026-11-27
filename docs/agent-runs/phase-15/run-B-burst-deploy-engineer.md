# Phase 15, Experiment B (hadoop burst and elasticity), attempt 1: deploy-engineer report (condensed)

Assembled by the orchestrator from deploy-engineer's final report, 2026-11-26 (UTC). Account ID redacted. B0 (null control) not run: the human approved only B.

```text
STATUS: COMPLETE (script exit 0, RESULT status=COMPLETED)
Run ID: run:v1:a538d9cca8460fae88b734f5f328c1db6ed5b94ec064fc7bf49a5f1686205987
Execution: dev-hadoop-b383a5f8005a-a538d9cca8460fae, 21:09:32Z to 21:49:26Z (39 min 54 s), SUCCEEDED
PROFILE profile=burst reducers=24 export_partitions=8 shuffle_partitions=48 cooldown_seconds=600 input_set=sample-v1
git_sha b383a5f8005a; jar_git_sha 793b7eb5ebd9 (allowed ancestor). Pre-run: NAT available, data-subnet
0.0.0.0/0 -> NAT active (21:07:31Z).
Cluster j-02986293U4DC4WG2PAH3: ready 21:14:19Z (4 min 47 s); TERMINATED (USER_REQUEST) 21:48:45Z;
NormalizedInstanceHours 32.
Steps: dblp-jobs-1-6 214.4 s (default 62.6 s); source-jobs-2-3-45-7 570.1 s (default 168.1 s);
burst-cooldown 602.1 s. Step Functions .sync adds ~4.5 min idle per transition.
Scaling (describe-cluster every 60-120 s; list-instances exact times; CloudWatch 5-min):
  scale-out: CORE requested 2 -> 3 between 21:19:30 and 21:20:56; node created 21:21:35Z, ready 21:23:41Z;
             ContainerPending max 23 (21:15), 56 (21:20), 142 (21:25); YARNMemoryAvailablePercentage 0.
  scale-in:  CORE requested 3 -> 2 between 21:26:38 and 21:27:58 (step 2 ended 21:27:42); node removed
             21:30:56Z (an original core node); completed before the cooldown step began (21:32:17Z).
  Core never exceeded the cap of 3; primary stayed 1.
Counters: application counters identical to attempt 5 on every job (dblp 13 -> 7 accepted, 6 rejects;
teams 7, pairs 285; source 17 -> 11; exact-ids 20 keys; blocking 17 blocks, 968 candidates; export 1459).
Launched reduces 2 -> 24 per job (graph-export 2 -> 8); maps rose accordingly (e.g. exact-ids 4 -> 48).
Output: 210 objects under bounded-smoke/hadoop/env=dev/run=run-v1-a538d9cc...5987/snapshot=sample-manifest-v1.
EMR created no SGs or endpoints; alarms none; termination verified independently; exact account grep 0.
Record reports/deployments/phase-15/B-hadoop-burst-attempt1.record; evidence
reports/deployments/phase-15/B-hadoop-burst-attempt1-evidence/ (21 files; 20 under SHA256SUMS).
Cost (estimated): ~2.06 node-hours, about USD 0.49 EMR/EC2 plus ~USD 0.03 NAT share; within USD 3.00.
Caveat: single run, no null control; attempt 5 (default profile) stayed at 2 core (informal comparison).
```

## Orchestrator notes

- Phase 15 EMR spend (estimated): A about USD 0.45, F about 0.09, B about 0.52; NAT on since 2026-11-26T01:58:55Z (about USD 1.00 by 21:55Z). Plan step 6: NAT-off plan and human apply next.
