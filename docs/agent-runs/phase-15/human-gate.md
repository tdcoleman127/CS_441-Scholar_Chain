## Phase 15 human decisions (2026-11-25)
- Option A: runtime stays in fixture mode; aws-mode gaps documented as limitations. Deadline extended by two days; target Phases 15-16 today.
- Essentials approved: E1-E11 as listed by the orchestrator (infra fixes, Spark config and pairs, runner role plan and apply, uploads, Experiments A, F, B, D, real-DBLP extract and second run, Phase 16 evaluations, human ratings).
- Experiment B: approved fixes D1 (ComputeLimits off-by-one), D2 (enable_nat_gateway toggle, on only for the experiment window, egress only), D3 (opt-in burst profile, capped, plus bounded cooldown step), S1 (narrow clean-tree and ancestor-jar fix). emr_core_max_instance_count = 3.
- Spark Part A and Part B on EMR: approved; spark-engineer adds the bounded-dev config and path pairs under modules/spark/. Human runs ResolveMain (ER) between the Hadoop and Spark stages.
- Data: synthetic committed samples for the first run; real-DBLP bounded extract for a second run.
- Cost bounds approved (estimated): A USD 2.00, F 1.50, D 0.50, B 3.00, B0 0.60; Phase 15 total at most USD 8 against the USD 25 budget.
- Gold-set raw file 04-er-gold-eval-v5.txt: an accidental re-run overwrote the committed file; restored from git. The re-run's metric lines were identical (repeatability note).

- Phase 15 plan approved: dev-3ac92ba5dac9-20261125T214659Z.tfplan, sha256 b3440cb71c0cef9fac83b2fdd608ace435ddbd1fe9c3bb4a1d99526227bdcf02; 2 add / 1 change / 0 destroy; adds pipeline-runner role (trusts ScholarChainAdmin SSO role only); enables EMR managed scaling (min 2, max 3); no network or runtime change. Applied by the human outside Claude with scholarchain-admin.

- A-hadoop-attempt1 FAILED at CreateCluster (elasticmapreduce:AddTags denied); no cluster, no cost; kept as negative evidence. The human redacted the account ID from the record's steps= field (script defect, fixed in this commit).
- IAM security change approved: step-functions role gains AddTags, PutAutoTerminationPolicy, PutManagedScalingPolicy on dev-tagged clusters only. PutManagedScalingPolicy kept without an AWS doc citation to avoid a second CreateCluster failure; review after the first successful run.
- NAT window extended to all Phase 15 pipeline runs (A, ER, Spark, F, B), because EMR auto-termination and managed scaling need the public endpoint; NAT turned off by a final plan after B.

- Phase 15 plan 2 approved: dev-efcdaac45b9c-20261126T014837Z.tfplan, sha256 816fddd2f5a8896968a1b19ec9dfefcb1608a1a64b63dfc2287f7dd85e018dca; 4 add / 5 change / 0 destroy / 0 replace; NAT gateway for data subnets (egress only) and 3 step-functions IAM statements (AddTags, PutAutoTerminationPolicy, PutManagedScalingPolicy; dev-tag scoped). Applied by the human outside Claude with scholarchain-admin, with no pipeline run active.


jar sha=c646e9f99e36c912814fe7d4229247be2bedbf10
jar sha did not print the expected efcdaac45b9c0728344b345ae3df8bcd71c86c6d, built from a different commit

- Phase 15 plan 3 approved: dev-98ad0482c78a-20261126T023317Z.tfplan, sha256 abef5f4fdec0cb276c636ae3d643cad1ec3834c8579d4e4cbf36489f4de88d63; 1 add / 0 change / 0 destroy; creates the EMR cleanup service-linked role (AWSServiceRoleForEMRCleanup) required by EMR cluster validation. Applied by the human outside Claude with scholarchain-admin.


EMR has been failing multiple times while el creating the cluster, for difetnt set up gaps
Currently on attempts 3-4
"No EMR job has run yet. EMR spend is about $0. NAT costs about $0.05 an hour."

- Phase 15 plan 4 approved: dev-398d5ea79925-20261126T104205Z.tfplan, sha256 389a50fa4366de691c67cd65282560489b769cae251fe359b6d1df8263b8086a; 0 add / 3 change / 0 destroy; adds the for-use-with-amazon-emr-managed-policies tag to the EMR CreateCluster request and the VPC (required by AmazonEMRServicePolicy_v2), and grants the pipeline runner read-only elasticmapreduce:ListInstanceGroups and ListBootstrapActions on dev-tagged clusters (security change approved). Applied by the human outside Claude with scholarchain-admin.


Attempt 4 fail possible reason
infra-engineer added an allow-all outbound rule to the EMR primary and core security groups, and to nothing else. It confirmed this against the AWS guide "Working with Amazon EMR-managed security groups". That page gives all outbound traffic as the default for nodes in a private subnet, and says EMR adds missing inbound rules but never outbound ones. That explains the attempt 4 failure.

- Phase 15 plan 5 approved: dev-602d2b1a8a01-20261126T191333Z.tfplan, sha256 c6760545009d5645d9c469c9b53a146d17ad5f880c3f2bf78969cf3fde8510a2; 2 add / 0 change / 0 destroy; adds all-traffic IPv4 egress (0.0.0.0/0) to the EMR primary and core security groups only (EMR's documented private-subnet default; egress only, no public IPs). Security change approved, acknowledged as an exception to "security groups chained by service role". Option A: final EMR attempt (attempt 5). Applied by the human outside Claude with scholarchain-admin.
