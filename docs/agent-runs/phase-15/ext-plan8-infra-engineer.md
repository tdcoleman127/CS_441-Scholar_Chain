# Phase 15 extension: Plan 8 bundle, infra-engineer (condensed)

Assembled by the orchestrator from infra-engineer's final report, 2026-11-27 (UTC). No plan run (tree dirty), no commit, no AWS mutation.

```text
STATUS: COMPLETE (security scan not run: checkov not installed; plan pending human commit)
Validation: fmt and validate OK (both roots); terraform test 34 passed, 0 failed (new spark_bootstrap 5,
aws_mode_infra 8); check.sh --skip-sbt gates 0-7 OK (3b PG-RESULT pass=90 fail=0; 3c 7 STATIC-OK;
datasets 382/0); gate 9 FAIL from concurrent writers (experiment-engineer), not attributable.
PART 1 NAT fix: create_before_destroy on aws_route_table.data and aws_route.data_nat_egress (gate 3c checks).
PART 2 Spark on EMR (Scala 2.13): bootstrap installs Apache Spark 3.5.8 _2.13 from artifacts/spark-dist/
(human-uploaded, SHA-512 pinned in tfvars), strips its Hadoop client jars, uses EMR's hadoop classpath and EMRFS
(s3:// unchanged). New state CreateClusterSparkScala213 when input sparkScala213Bootstrap=true; empty SHA fails
before any cluster. Switch SCHOLARCHAIN_SPARK_RUNTIME=scala213 (default) | emr (old args byte-identical).
Residual risk: classpath mixing proven only by an EMR run; s3a fallback not implemented.
Jar gate: datasets/input-sets/ added to PG_JAR_DIFF_ALLOWED_PREFIXES (3 gate-3b tests).
PART 3 aws-mode infra: embedding queue + DLQ (maxReceiveCount 3) + DLQ alarm + dashboard; worker autoscaling
(target tracking on visible messages per running task, min 1, max 3); Container Insights toggle; interface
endpoints bedrock_runtime, s3vectors, sqs (app subnets have no NAT); Neptune Serverless (USD 0.1608/NCU-h,
verified; min 1 NCU, max 2.5).
PART 4 data-load path: one-off ECS task family scholarchain-dev-release-loader (role, Neptune loader grant),
human-run via aws ecs run-task once an entrypoint exists.
IAM (security change): new release-loader role; worker_task gains embedding-queue consume, s3vectors:PutVectors,
semantic-context PutObject, two DynamoDB PutItem grants; ecs_execution log streams.
Expected plan (derived, everything on): about 27 add, 11 change, 3 destroy (task-definition replacements only);
no stateful replacement.
PART 0 inventory, application gaps for aws mode (no code exists for these):
  storage-engineer: release loader (Part B -> graph JSONL, Neptune bulk-load CSV, DynamoDB, embedding queue);
    Neptune loader-job client; live Neptune GraphStore (UnavailableGraphStore today); SQS adapter.
  service-engineer: worker subcommand; load-release subcommand; Neptune store wiring in AwsComposition.
  rag-engineer: Bedrock embedder (only a hashed fake exists); Bedrock synthesis client; semantic summaries;
    S3 Vectors retrieval in aws mode. Model mismatch: rag Titan v2 vs Terraform Nova 2 (human decision).
  spark-engineer: JSON-lines copy of Part B export tables (services image has no Parquet reader).
  build-engineer: sqs and neptunedata SDK artifacts.
Today AwsComposition uses only S3 and DynamoDB; the only Main subcommand is hash-api-key.
```
