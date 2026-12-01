# ScholarChain service limits and Region availability

Owner: documentation-engineer. Written 2026-11-29 (UTC) at HEAD `8c101ef` from the Terraform code, the
application code, and committed read-only evidence. No AWS call was made for this document, and AWS
service quotas (account-level limits) were not read. Line numbers refer to HEAD `8c101ef`, except the
embedding-model row and note in section 6, updated 2026-11-30 at commit `4d50bb1`.

Status values:

- **VERIFIED (code)**: read in the Terraform or Scala source at the cited file and line. This is the
  configured value. It says nothing about the deployed value unless a second source confirms it.
- **VERIFIED (deployed)**: also observed in a committed read-only inventory or run record.
- **UNVERIFIED**: not checked against AWS documentation, service quotas, or a live call. The value is
  shown as configured, and is never asserted as an AWS fact.

The final plan at HEAD `1a16559` showed "No changes" (plan sha256 `abca61af...ee86`,
[step 2 report](agent-runs/phase-17/step2-final-infra-infra-engineer.md)). So the deployed resources
match the Terraform configuration together with the human's uncommitted `dev.tfvars`. That file is not
read here, so overrides of the defaults below are known only where a record shows them.

## 1. Region and environment

| Item | Value | Source | Status |
|---|---|---|---|
| Region | `us-east-1` only (validation rejects any other) | `infra/terraform/envs/dev/variables.tf:1-10` | VERIFIED (deployed): every inventory line is in us-east-1 ([inventory](agent-runs/phase-17/inventory-before-cleanup-dev.txt)) |
| Environment | `dev` only | `infra/terraform/envs/dev/variables.tf:12-21`; docs/agents.md section 7 | VERIFIED (code) |
| Availability Zones | `us-east-1a`, `us-east-1b` | `variables.tf:81-85` | VERIFIED (deployed): subnets public/app/data in both AZs (inventory section 3) |
| Budget | USD 25 (`budget_limit_usd`) | `variables.tf:31-35` | VERIFIED (code) |

Region availability. A service counts as available in us-east-1 here only when a resource of it exists
or ran there in the evidence:

| Service | Availability evidence | Status |
|---|---|---|
| Amazon EMR (release `emr-7.14.0`, m5.xlarge) | 14 terminated clusters (inventory section 1); run records under [reports/deployments/phase-15/](../reports/deployments/phase-15/) and [phase-16/](../reports/deployments/phase-16/) | VERIFIED (deployed) |
| ECS on Fargate, ALB | api service running 1 task, ALB active (inventory sections 2-3) | VERIFIED (deployed) |
| DynamoDB | 5 tables ACTIVE (inventory section 5) | VERIFIED (deployed) |
| S3 Vectors | 1 vector bucket, 5 indexes (inventory section 6) | VERIFIED (deployed): resources exist. No vector was written or queried |
| Step Functions | state machine `scholarchain-dev-pipeline` (inventory section 1) | VERIFIED (deployed) |
| Amazon Neptune Serverless | not created (`enable_neptune` off, inventory section 4) | UNVERIFIED |
| Amazon Bedrock (generation and embedding models) | never invoked | UNVERIFIED |
| OpenSearch | not implemented (inventory section 7) | n/a |

## 2. EMR (batch pipeline)

| Limit | Configured value | Terraform variable or script constant | Status |
|---|---|---|---|
| EMR release | `emr-7.14.0` (only 7.x accepted) | `emr_release_label`, `variables.tf:222-231` | VERIFIED (deployed): the runs used it ([results-summary limitation 4](../experiments/phase-15/results-summary.md#limitations)) |
| Instance type, primary and core | `m5.xlarge`, On-Demand only | `emr_instance_type`, `variables.tf:233-237` | VERIFIED (deployed): A-real used 1 primary + 2 core m5.xlarge ([results-summary, A-real](../experiments/phase-15/results-summary.md#a-real-end-to-end-on-emr-on-real-dblp-data-dblp-real-10k)) |
| Core nodes | default 2; allowed 1..3 | `emr_core_instance_count`, `variables.tf:239-248` | VERIFIED (code) |
| Managed-scaling ceiling | default 2 (equal to the core count means fixed size, no managed scaling); allowed 1..3; must be at least the core count | `emr_core_max_instance_count`, `variables.tf:250-265`; policy built in `infra/terraform/modules/workflow/main.tf:152-161` | VERIFIED (deployed): the B and B-real runs used core 2..3 and never exceeded 3 ([results-summary, B-real](../experiments/phase-15/results-summary.md#b-real-elasticity-on-real-data-dblp-real-10k-burst-profile)) |
| Idle auto-termination | 1800 s (60..3600) | `emr_idle_timeout_seconds`, `variables.tf:307-316` | VERIFIED (code) |
| Steps per execution | 6 (1..10) | `emr_max_steps`, `variables.tf:318-327` | VERIFIED (code) |
| Step timeout | 3600 s (60..3600) | `emr_step_timeout_seconds`, `variables.tf:329-338`; `MAX_STEP_TIMEOUT_SECONDS=3600`, `scripts/run-bounded-pipeline.sh:153` | VERIFIED (code) |
| Spark k-core round cap | 200 (raised from 20 by repair 6) | `SPARK_KCORE_MAX_ROUNDS=200`, `scripts/run-bounded-pipeline.sh:179` | VERIFIED (deployed): Part B attempt 2 and the Phase 16 rerun record `kcore_max_rounds=200` ([P16 record](../reports/deployments/phase-16/P16-spark-part-b-real-pairs.record)) |
| Smoke-profile reducers | 2 | `SMOKE_REDUCERS=2`, `scripts/run-bounded-pipeline.sh:162` | VERIFIED (code) |
| Spark Scala 2.13 bootstrap | tarball key `artifacts/spark-dist/spark-3.5.8-bin-hadoop3-scala2.13.tgz`; disabled while the SHA-512 is empty | `spark_scala213_dist_key`, `spark_scala213_dist_sha512`, `variables.tf:280-305`; `infra/terraform/modules/workflow/files/bootstrap-spark-scala213.sh` | VERIFIED (deployed): the Phase 16 record shows `spark_runtime=scala213 spark_bootstrap=true` |
| NAT gateway (for the managed-scaling metrics collector) | default off | `enable_nat_gateway`, `variables.tf:267-276` | VERIFIED (deployed): off. NAT deleted 2026-11-29T01:13:34Z ([Phase 16 human gate](agent-runs/phase-16/human-gate.md)); 0 NAT gateways in the inventory |

## 3. Runtime: ECS on Fargate and the ALB

| Limit | Configured value | Source | Status |
|---|---|---|---|
| Task size, api, worker, embedding_ingestion | 512 CPU units, 1024 MiB each; X86_64 | `infra/terraform/envs/dev/main.tf:251-254`; `infra/terraform/modules/runtime/main.tf:228-236` | VERIFIED (code) |
| api desired count | 1 (only 0 or 1 accepted in dev) | `api_desired_count`, `variables.tf:425-433` | VERIFIED (deployed): desired 1, running 1 (inventory section 2) |
| worker desired count | 0 (0 or 1); no worker consumer exists | `worker_desired_count`, `variables.tf:435-444` | VERIFIED (deployed): desired 0, running 0 |
| Worker autoscaling | off; ceiling 3 (1..3); target backlog 10 per task | `variables.tf:477-524`; `modules/runtime/main.tf:389-400` | VERIFIED (code). Never active: no worker consumer exists (experiment C NOT RUN) |
| Container Insights | default off | `enable_container_insights`, `variables.tf:465-475` | VERIFIED (code). It was on during Phase 15 plan 8 and turned off by the Phase 16 NAT-off plan ([Phase 16 human gate](agent-runs/phase-16/human-gate.md)) |
| Service port | 8080 | `service_port`, `variables.tf:214-218`; `ServiceSettings.scala:12` | VERIFIED (code) |
| ALB | application, internet-facing, `drop_invalid_header_fields = true`, idle timeout 60 s | `modules/runtime/main.tf:253-259` | VERIFIED (deployed): ALB internet-facing, active (inventory section 3) |
| ALB listener | HTTP, port 80 | `modules/runtime/main.tf:296-297`; `alb_listener_port`, `modules/runtime/variables.tf:166-169` | VERIFIED (code) |
| ALB ingress CIDRs | `0.0.0.0/0` by default | `alb_ingress_cidrs`, `variables.tf:87-91` | VERIFIED (code). Accepted for short fixture sessions in the [Phase 14 human gate](agent-runs/phase-14/human-gate.md) |
| Target deregistration delay | 15 s | `modules/runtime/main.tf:277` | VERIFIED (code) |
| ALB health check path | `/healthz` | `health_check_path`, `variables.tf:452-461` | VERIFIED (code) |
| Interface endpoints | all off by default; one AZ by default | `interface_endpoints`, `interface_endpoint_az_count`, `variables.tf:93-119` | VERIFIED (deployed): ecr.api, ecr.dkr, logs, secretsmanager on (inventory section 3); bedrock_runtime, s3vectors, sqs off |

## 4. API limits (services code; not overridden by Terraform)

Terraform passes only `SCHOLARCHAIN_SVC_PORT` to the container (`modules/runtime/main.tf:57`), so the
other settings below run at their code defaults.

| Limit | Default (allowed range) | Source | Status |
|---|---|---|---|
| Rate limit per principal | 2 requests/s, burst 10 (1..1000 and 1..10000) | `modules/services/src/main/scala/edu/uic/cs441/scholarchain/services/config/ServiceSettings.scala:31-32, 105-106` | VERIFIED (deployed): 2xx throughput plateaued at 2.000 req/s at 1, 3, 5, and 10 clients in experiment D ([evaluation.md section 5](evaluation.md#5-performance-and-elasticity)) |
| Request body | 16384 bytes (256..1048576) | `ServiceSettings.scala:14, 53` | VERIFIED (code) |
| Synchronous deadline | 8000 ms (100..30000) | `ServiceSettings.scala:15, 54` | VERIFIED (code) |
| Question length | 500 characters | `modules/services/.../services/api/QueryRequest.scala:57` | VERIFIED (code) |
| `graphLimit` | 1..100 | `modules/storage/src/main/scala/edu/uic/cs441/scholarchain/storage/graph/GraphQueries.scala:63` | VERIFIED (code) |
| `maxPathDepth` | 1..4; at most 20 paths; graph timeout 10000 ms | `GraphQueries.scala:64-67` | VERIFIED (code) |
| `vectorLimit` | 0..10 (`SemanticContext.MaxItems`) | [api-reference.md](api-reference.md#post-v1query) | VERIFIED (code) |
| Idempotency and query records | in memory, per api task | `Records.scala:103-107` (F3b, [results-summary](../experiments/phase-15/results-summary.md#f3-f4-f3b-fixture-api-human-run-sealed)) | VERIFIED (deployed): the key store did not survive a task replacement (F3b) |

## 5. Data stores

| Limit | Configured value | Source | Status |
|---|---|---|---|
| DynamoDB capacity mode | on-demand (`PAY_PER_REQUEST`) | `infra/terraform/modules/dynamodb/main.tf:63` | VERIFIED (code) |
| DynamoDB protection | point-in-time recovery block; deletion protection on unless `data_cleanup_mode` | `modules/dynamodb/main.tf:82, 94` | VERIFIED (deployed): 5 tables, deletion protection ON, item count estimate 0 in every table (inventory section 5) |
| DynamoDB query page | at most 100 items per query (code) | `modules/storage/.../storage/kv/KeyValueStore.scala:71` | VERIFIED (code) |
| S3 Vectors indexes | 5 indexes; float32; dimension 1024 (validation accepts only 1024); cosine; non-filterable key `textRef` | `infra/terraform/modules/vectors/main.tf:37-90`; `embedding_dimension`, `variables.tf:160-169` | VERIFIED (deployed) for the 5 index names (inventory section 6); dimension and metric VERIFIED (code) |
| S3 Vectors client bounds | PutVectors batch at most 500; topK 1..30; GetVectors at most 100 keys; metadata string at most 256 characters; filterable metadata at most 2048 bytes | `modules/storage/.../storage/vectors/VectorStore.scala:70, 73, 166-170` | VERIFIED (code). These are this layer's own bounds. Whether they sit inside the AWS service limits is UNVERIFIED (no AWS documentation was read for this document) |
| Neptune Serverless | engine 1.4.8.1; 1.0 to 2.5 NCU; deletion protection off in dev | `variables.tf:342-379` | VERIFIED (code). Not deployed (`enable_neptune` off) |
| S3 noncurrent versions, logs retention | 30 days, 30 days | `variables.tf:61-71` | VERIFIED (code) |
| KMS deletion window | 30 days (7..30) | `variables.tf:55-59` | VERIFIED (code) |

## 6. Models (configured, never exercised)

| Item | Value | Source | Status |
|---|---|---|---|
| Generation model | `amazon.nova-micro-v1:0` | `generation_model_id`, `variables.tf:148-152` | UNVERIFIED: never invoked. The runtime uses `TemplateSynthesizer` |
| Embedding model (Terraform) | `amazon.nova-2-multimodal-embeddings-v1:0` | `embedding_model_id`, `variables.tf:154-158` | UNVERIFIED: never invoked |
| Embedding model (rag code) | `amazon.nova-2-multimodal-embeddings-v1:0`, dimension 1024 (since commit `4d50bb1`; `amazon.titan-embed-text-v2:0` before it) | `EmbeddingModels.ProductionModelId` and `ProductionDimension`, `modules/rag/src/main/scala/edu/uic/cs441/scholarchain/rag/embedding/Embedder.scala:45, 54` (line numbers at `4d50bb1`); pinned to the Terraform defaults by `modules/rag/src/test/scala/edu/uic/cs441/scholarchain/rag/EmbeddingModelPinSuite.scala` | VERIFIED (code): equals the Terraform default. UNVERIFIED: never invoked |
| Configuration defaults | `placeholder-embedding-model`, `placeholder-generation-model` (`core-reference.conf`) | [release manifest section 6](../reports/releases/phase-17-final/manifest.md) | values in the deployed task environment NOT_VERIFIED (release manifest) |

Until commit `4d50bb1` (2026-11-30) the rag code named `amazon.titan-embed-text-v2:0` while the
Terraform default, the Bedrock IAM scope, and `SCHOLARCHAIN_EMBEDDING_MODEL_ID` used
`amazon.nova-2-multimodal-embeddings-v1:0` (follow-up P12-F1,
[phase-12 prompt](agent-runs/phase-12/prompt.md), lines 194-199). Neither path ran, so the mismatch
had no runtime effect. Commit `4d50bb1` set the rag constant to the Nova ID that human decision D13
names ([phase-12 human gate](agent-runs/phase-12/human-gate.md), lines 65-69), and
`EmbeddingModelPinSuite` (3 tests) asserts that the constant and the dimension equal the Terraform
`embedding_model_id` and `embedding_dimension` defaults (`variables.tf:154-163`). What this does not
show:

- The model has never been invoked. No Bedrock embedder exists, so nothing enforces at startup that
  the configured ID equals the constant (`Embedder.scala:27-30`).
- The 1024 dimension rests on the phase-12 record (orchestrator check against the Bedrock model cards,
  2026-11-19, [phase-12 prompt](agent-runs/phase-12/prompt.md) lines 183-189). The D13 entry itself
  names the model ID but no dimension. The source comment (`Embedder.scala:39-43`) says the ID was
  seen again on the Bedrock model card on 2026-11-30 and the dimension was not re-checked then.
  documentation-engineer did not read the model card for this document (section 7).
- The pin test reads the defaults in `variables.tf`. A `dev.tfvars` override would not be caught.

## 7. Threats to validity

- Configured values come from source. The human's `dev.tfvars` can override any Terraform default, and
  this document did not read it. Values marked VERIFIED (deployed) rest on the cited inventory or record.
- No AWS service quota and no AWS documentation page was checked. Statements about what AWS allows are
  left out.
- Line numbers drift. Re-check them at the submitted tag.
