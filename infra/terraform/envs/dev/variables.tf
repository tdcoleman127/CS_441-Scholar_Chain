variable "region" {
  description = "AWS Region (decision D2)."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = var.region == "us-east-1"
    error_message = "Only us-east-1 is approved (decision D2)."
  }
}

variable "environment" {
  description = "Environment name. Only dev is approved (docs/agents.md section 7)."
  type        = string
  default     = "dev"

  validation {
    condition     = var.environment == "dev"
    error_message = "Only the dev environment is approved."
  }
}

# ---- Cost and safety ----------------------------------------------------------------------------

variable "budget_notification_emails" {
  description = "Budget alert recipients. No default (decision D1); set only in the uncommitted dev.tfvars."
  type        = list(string)
  sensitive   = true
}

variable "budget_limit_usd" {
  description = "Project budget in USD (decision D1)."
  type        = number
  default     = 25
}

variable "budget_start_date" {
  description = "Budget period start (YYYY-MM-DD_HH:MM, UTC)."
  type        = string
  default     = "2026-11-01_00:00"
}

variable "activate_cost_allocation_tags" {
  description = "Activate the scholarchain:* cost-allocation tags. Turn on only after Billing has seen the tags."
  type        = bool
  default     = false
}

variable "data_cleanup_mode" {
  description = "Course cleanup mode: lets terraform destroy remove non-empty data buckets and shortens KMS and secret recovery windows to the minimum. false except during an approved cleanup."
  type        = bool
  default     = false
}

variable "kms_deletion_window_days" {
  description = "KMS key deletion window (7..30)."
  type        = number
  default     = 30
}

variable "noncurrent_version_retention_days" {
  description = "Days to keep noncurrent object versions in data buckets."
  type        = number
  default     = 30
}

variable "log_retention_days" {
  description = "Days to keep objects in the logs bucket."
  type        = number
  default     = 30
}

# ---- Network ------------------------------------------------------------------------------------

variable "vpc_cidr" {
  description = "VPC CIDR."
  type        = string
  default     = "10.42.0.0/16"
}

variable "availability_zones" {
  description = "Two AZs in us-east-1."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "alb_ingress_cidrs" {
  description = "CIDRs allowed to reach the public ALB (part B creates the ALB only when enable_runtime is true)."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "interface_endpoints" {
  description = "Interface endpoint toggles (USD 0.01/h per AZ each). Turn on only the ones a running component needs. sqs is optional (default false) so existing tfvars stay valid."
  type = object({
    ecr_api         = bool
    ecr_dkr         = bool
    logs            = bool
    secretsmanager  = bool
    bedrock_runtime = bool
    s3vectors       = bool
    sqs             = optional(bool, false)
  })
  default = {
    ecr_api         = false
    ecr_dkr         = false
    logs            = false
    secretsmanager  = false
    bedrock_runtime = false
    s3vectors       = false
    sqs             = false
  }
}

variable "interface_endpoint_az_count" {
  description = "AZs hosting interface endpoint ENIs (1 or 2)."
  type        = number
  default     = 1
}

# ---- Identity -----------------------------------------------------------------------------------

variable "deployer_principal_arns" {
  description = "IAM principal ARNs allowed to assume the deployment role. Empty: no deployment role."
  type        = list(string)
  default     = []
}

variable "create_emr_cleanup_service_linked_role" {
  description = <<-EOT
    Phase 15: create the account-wide EMR service-linked role AWSServiceRoleForEMRCleanup (EMR refuses
    to launch a cluster without it, and the Step Functions role may not create it). Default true for
    dev. Set false if the role already exists outside this state (import it instead). Deleting it
    (destroy or cleanup) fails while any EMR cluster in the account is not terminated.
  EOT
  type        = bool
  default     = true
}

variable "pipeline_runner_principal_arns" {
  description = "IAM principal ARNs allowed to assume scholarchain-<env>-pipeline-runner (scripts/run-bounded-pipeline.sh). Empty: no pipeline-runner role."
  type        = list(string)
  default     = []
}

# ---- Models (decision D13) ----------------------------------------------------------------------

variable "generation_model_id" {
  description = "Bedrock generation model (SCHOLARCHAIN_GENERATION_MODEL_ID)."
  type        = string
  default     = "amazon.nova-micro-v1:0"
}

variable "embedding_model_id" {
  description = "Bedrock embedding model (SCHOLARCHAIN_EMBEDDING_MODEL_ID)."
  type        = string
  default     = "amazon.nova-2-multimodal-embeddings-v1:0"
}

variable "embedding_dimension" {
  description = "Embedding dimension for every S3 Vectors index (EmbeddingModels.ProductionDimension = 1024)."
  type        = number
  default     = 1024

  validation {
    condition     = var.embedding_dimension == 1024
    error_message = "Every S3 Vectors index uses dimension 1024 (decision D13, modules/rag ProductionDimension)."
  }
}

# ---- Toggles (decisions D7, D8) -----------------------------------------------------------------

variable "enable_runtime" {
  description = "Create the ECS services and the ALB (decision D8). Default false. Needs image_tag, release_run_id, runtime_algorithm_env, and the ECR, logs, and Secrets Manager interface endpoints (no NAT)."
  type        = bool
  default     = false

  validation {
    condition = !var.enable_runtime || (
      var.interface_endpoints.ecr_api && var.interface_endpoints.ecr_dkr &&
      var.interface_endpoints.logs && var.interface_endpoints.secretsmanager
    )
    error_message = "enable_runtime needs interface_endpoints ecr_api, ecr_dkr, logs, and secretsmanager (private subnets have no NAT, decision D10)."
  }

  validation {
    condition     = !var.enable_runtime || can(regex("^[0-9a-f]{40}$", var.image_tag))
    error_message = "enable_runtime needs image_tag set to the full Git SHA of a pushed image."
  }

  validation {
    condition     = !var.enable_runtime || can(regex("^run:v1:[0-9a-f]{64}$", var.release_run_id))
    error_message = "enable_runtime needs release_run_id (SCHOLARCHAIN_RELEASE_RUN_ID, run:v1:<64 hex>)."
  }

  validation {
    condition = !var.enable_runtime || alltrue([
      for k in [
        "SCHOLARCHAIN_ER_POLICY_VERSION", "SCHOLARCHAIN_ER_AUTO_MATCH_THRESHOLD", "SCHOLARCHAIN_ER_REVIEW_THRESHOLD",
        "SCHOLARCHAIN_GRAPH_WINDOW_START_YEAR", "SCHOLARCHAIN_GRAPH_WINDOW_END_YEAR", "SCHOLARCHAIN_GRAPH_POLICY_VERSION",
        "SCHOLARCHAIN_BRIDGE_ALGORITHM", "SCHOLARCHAIN_BRIDGE_MAX_ITERATIONS", "SCHOLARCHAIN_BRIDGE_MIN_EDGE_WEIGHT",
      ] : contains(keys(var.runtime_algorithm_env), k)
    ])
    error_message = "enable_runtime needs every algorithm key in runtime_algorithm_env (core ConfigLoader has no defaults for them)."
  }
}

variable "enable_neptune" {
  description = "Create Neptune Serverless (decision D7). Default false."
  type        = bool
  default     = false
}

variable "service_port" {
  description = "REST API container port (ServiceSettings default port 8080)."
  type        = number
  default     = 8080
}

# ---- EMR transient cluster (decisions D5, D6) ---------------------------------------------------

variable "emr_release_label" {
  description = "EMR release. emr-7.14.0 matches project/Versions.scala (hadoop 3.4.2, spark 3.5.8) and the AL2023 system buckets in modules/iam."
  type        = string
  default     = "emr-7.14.0"

  validation {
    condition     = can(regex("^emr-7\\.[0-9]+\\.[0-9]+$", var.emr_release_label))
    error_message = "Only EMR 7.x releases match the IAM system-bucket pattern (AL2023)."
  }
}

variable "emr_instance_type" {
  description = "Primary and core instance type (On-Demand only, decision D6)."
  type        = string
  default     = "m5.xlarge"
}

variable "emr_core_instance_count" {
  description = "On-Demand core nodes per run."
  type        = number
  default     = 2

  validation {
    condition     = var.emr_core_instance_count >= 1 && var.emr_core_instance_count <= 3
    error_message = "emr_core_instance_count must be 1..3 in dev. Raising it needs human approval."
  }
}

variable "emr_core_max_instance_count" {
  description = "Managed-scaling ceiling for core nodes. Equal to emr_core_instance_count: fixed size, no managed scaling."
  type        = number
  default     = 2

  validation {
    condition     = var.emr_core_max_instance_count >= 1 && var.emr_core_max_instance_count <= 3
    error_message = "emr_core_max_instance_count must be 1..3 in dev. Raising it needs human approval."
  }

  # Phase 15: a ceiling below the core size would silently disable managed scaling; refuse it.
  validation {
    condition     = var.emr_core_max_instance_count >= var.emr_core_instance_count
    error_message = "emr_core_max_instance_count must be >= emr_core_instance_count (equal = fixed size)."
  }
}

variable "enable_nat_gateway" {
  description = <<-EOT
    Phase 15 D2: one NAT gateway (one Elastic IP) in public subnet 0 plus a default route for the
    private data subnets only, so the EMR managed-scaling metrics collector can reach its public
    endpoint. Egress only, no ingress. Estimated USD 0.045/h + USD 0.045/GB + USD 0.005/h public
    IPv4 (us-east-1). Turn on only for an experiment window; default false.
  EOT
  type        = bool
  default     = false
}

# ---- Spark Scala 2.13 on EMR (Phase 15 plan 8) --------------------------------------------------

variable "spark_scala213_dist_key" {
  description = "Artifacts-bucket key of the Apache Spark Scala 2.13 tarball the human uploads (the EMR instance role reads artifacts/*)."
  type        = string
  default     = "artifacts/spark-dist/spark-3.5.8-bin-hadoop3-scala2.13.tgz"

  validation {
    condition     = can(regex("^artifacts/spark-dist/[A-Za-z0-9._-]+\\.tgz$", var.spark_scala213_dist_key))
    error_message = "spark_scala213_dist_key must be artifacts/spark-dist/<name>.tgz (the EMR instance role reads artifacts/*)."
  }
}

variable "spark_scala213_dist_sha512" {
  description = <<-EOT
    SHA-512 (128 lowercase hex) of the tarball at spark_scala213_dist_key, copied from Apache's
    published .sha512 file after the human verified the download against it. Empty (default): the
    Spark Scala 2.13 bootstrap is disabled (no CreateClusterSparkScala213 path, no bootstrap object),
    and the state machine refuses sparkScala213Bootstrap inputs before creating a cluster.
  EOT
  type        = string
  default     = ""

  validation {
    condition     = var.spark_scala213_dist_sha512 == "" || can(regex("^[0-9a-f]{128}$", var.spark_scala213_dist_sha512))
    error_message = "spark_scala213_dist_sha512 must be empty (disabled) or 128 lowercase hex characters (no spaces, no file name)."
  }
}

variable "emr_idle_timeout_seconds" {
  description = "Auto-termination idle timeout (backstop if the state machine cannot terminate)."
  type        = number
  default     = 1800

  validation {
    condition     = var.emr_idle_timeout_seconds >= 60 && var.emr_idle_timeout_seconds <= 3600
    error_message = "Use 60..3600 seconds."
  }
}

variable "emr_max_steps" {
  description = "Most EMR steps one pipeline execution may add."
  type        = number
  default     = 6

  validation {
    condition     = var.emr_max_steps >= 1 && var.emr_max_steps <= 10
    error_message = "Use 1..10."
  }
}

variable "emr_step_timeout_seconds" {
  description = "Per-step timeout; matches run-bounded-pipeline.sh MAX_STEP_TIMEOUT_SECONDS."
  type        = number
  default     = 3600

  validation {
    condition     = var.emr_step_timeout_seconds >= 60 && var.emr_step_timeout_seconds <= 3600
    error_message = "Use 60..3600 seconds."
  }
}

# ---- Neptune (decision D7; course cleanup mode is explicit here) -------------------------------

variable "neptune_engine_version" {
  type    = string
  default = "1.4.8.1"
}

variable "neptune_parameter_group_family" {
  type    = string
  default = "neptune1.4"
}

variable "neptune_min_capacity" {
  description = "Lowest allowed Neptune Serverless minimum (1.0 NCU)."
  type        = number
  default     = 1.0
}

variable "neptune_max_capacity" {
  description = "Decision D7: 2.5 NCU."
  type        = number
  default     = 2.5
}

variable "neptune_deletion_protection" {
  description = "false in dev only (course cleanup mode, decision D7). A persistent environment sets true."
  type        = bool
  default     = false
}

variable "neptune_skip_final_snapshot" {
  description = "true in dev only (course cleanup mode, decision D7). A persistent environment sets false."
  type        = bool
  default     = true
}

variable "neptune_backup_retention_days" {
  type    = number
  default = 1
}

# ---- Runtime compute (decisions D8, D11, D12) ---------------------------------------------------

variable "image_tag" {
  description = "Full Git SHA of the services image in ECR. Empty: no task definitions are registered."
  type        = string
  default     = ""

  validation {
    condition     = var.image_tag == "" || can(regex("^[0-9a-f]{40}$", var.image_tag))
    error_message = "image_tag must be empty or a full 40-character Git SHA."
  }
}

variable "runtime_mode" {
  description = "SCHOLARCHAIN_RUNTIME_MODE for the API and worker (modules/services Main.scala). aws (default) serves the release named by release_run_id from S3 and DynamoDB. fixture serves the built-in SYNTHETIC release (services LocalFixture) and reads no data store; Phase 14 only, before real data is loaded."
  type        = string
  default     = "aws"

  validation {
    condition     = contains(["aws", "fixture"], var.runtime_mode)
    error_message = "runtime_mode must be exactly \"aws\" or \"fixture\"."
  }
}

variable "release_run_id" {
  description = "SCHOLARCHAIN_RELEASE_RUN_ID for the API and worker (run:v1:<64 hex>)."
  type        = string
  default     = ""
}

variable "runtime_algorithm_env" {
  description = "SCHOLARCHAIN_ER_*, SCHOLARCHAIN_GRAPH_*, and SCHOLARCHAIN_BRIDGE_* values for the release (no defaults in core). Non-secret."
  type        = map(string)
  default     = {}

  validation {
    condition = alltrue([
      for k in keys(var.runtime_algorithm_env) :
      can(regex("^SCHOLARCHAIN_(ER|GRAPH|BRIDGE)_[A-Z_]+$", k))
    ])
    error_message = "runtime_algorithm_env holds only SCHOLARCHAIN_ER_*, SCHOLARCHAIN_GRAPH_*, and SCHOLARCHAIN_BRIDGE_* keys."
  }
}

variable "api_desired_count" {
  type    = number
  default = 1

  validation {
    condition     = contains([0, 1], var.api_desired_count)
    error_message = "Desired count is 0 or 1 in dev (decision D8)."
  }
}

variable "worker_desired_count" {
  description = "0 until a worker consumer exists in modules/services."
  type        = number
  default     = 0

  validation {
    condition     = contains([0, 1], var.worker_desired_count)
    error_message = "Desired count is 0 or 1 in dev (decision D8)."
  }
}

variable "alb_deletion_protection" {
  description = "ALB deletion protection. false in dev so that enable_runtime=false removes the ALB without data_cleanup_mode (the ALB holds no data)."
  type        = bool
  default     = false
}

variable "health_check_path" {
  description = "ALB health check (human decision R1-F2). /healthz is liveness and needs no dependency. /readyz fails in AWS mode until the Neptune adapter exists (UnavailableGraphStore), so it stays an EXPECTED-FAIL smoke check."
  type        = string
  default     = "/healthz"

  validation {
    condition     = contains(["/readyz", "/healthz"], var.health_check_path)
    error_message = "Use /readyz or /healthz."
  }
}

# ---- aws runtime mode infrastructure (Phase 15 plan 8; extras X1, X3) ---------------------------

variable "enable_container_insights" {
  description = <<-EOT
    ECS Container Insights (standard, value "enabled") on the cluster. Publishes ECS/ContainerInsights
    metrics, including RunningTaskCount and DesiredTaskCount per service, which worker autoscaling
    divides by and experiments C and D record. Billed as CloudWatch custom metrics plus performance
    log ingestion (estimated USD 0.01-0.02/h for one cluster with two services; prorated hourly).
    Default false.
  EOT
  type        = bool
  default     = false
}

variable "enable_worker_autoscaling" {
  description = <<-EOT
    Application Auto Scaling on the worker service (experiment C, extra X3): min 1, max
    worker_autoscaling_max_capacity, target tracking on embedding-queue backlog per running task
    (SQS ApproximateNumberOfMessagesVisible / ECS/ContainerInsights RunningTaskCount). Needs
    enable_runtime, enable_container_insights, and worker_desired_count = 1 (the minimum, so an idle
    plan shows no desired-count drift). Default false.
  EOT
  type        = bool
  default     = false

  validation {
    condition     = !var.enable_worker_autoscaling || (var.enable_runtime && var.enable_container_insights)
    error_message = "enable_worker_autoscaling needs enable_runtime and enable_container_insights (RunningTaskCount is a Container Insights metric)."
  }

  validation {
    condition     = !var.enable_worker_autoscaling || var.worker_desired_count == 1
    error_message = "enable_worker_autoscaling needs worker_desired_count = 1 (the autoscaling minimum)."
  }

  validation {
    condition     = !var.enable_worker_autoscaling || var.interface_endpoints.sqs
    error_message = "enable_worker_autoscaling needs interface_endpoints.sqs: the worker in the private app subnets reaches the embedding queue only through it (the NAT route serves the data subnets only)."
  }
}

variable "worker_autoscaling_max_capacity" {
  description = "Worker autoscaling ceiling (dev cap 3). Raising it needs human approval."
  type        = number
  default     = 3

  validation {
    condition     = var.worker_autoscaling_max_capacity >= 1 && var.worker_autoscaling_max_capacity <= 3
    error_message = "worker_autoscaling_max_capacity must be 1..3 in dev."
  }
}

variable "worker_backlog_per_task_target" {
  description = "Target embedding-queue backlog per running worker task (messages). AWS: acceptable latency divided by the time per message."
  type        = number
  default     = 10

  validation {
    condition     = var.worker_backlog_per_task_target >= 1 && var.worker_backlog_per_task_target <= 1000
    error_message = "Use 1..1000 messages per task."
  }
}

variable "worker_command" {
  description = <<-EOT
    Container command of the worker service (Phase 15 plan 8: the embedding-queue consumer). Empty
    (default): the image default command, unchanged; no worker entrypoint exists in the services
    image yet (service-engineer).
  EOT
  type        = list(string)
  default     = []
}

variable "release_loader_command" {
  description = <<-EOT
    Container command of the one-off release-loader task (Phase 15 plan 8; the human starts it with
    ecs run-task). Empty (default): no release-loader task definition is registered, because no
    loader entrypoint exists in the services image yet (service-engineer and storage-engineer).
  EOT
  type        = list(string)
  default     = []
}

variable "embedding_ingestion_command" {
  description = "Command for the embedding-ingestion task. Empty: no ingestion entrypoint exists in code yet, so the pipeline has no ingestion branch."
  type        = list(string)
  default     = []
}

variable "flow_log_traffic_type" {
  type    = string
  default = "REJECT"
}

variable "cloudwatch_log_retention_days" {
  description = "Retention for every /scholarchain/dev/* log group and the Neptune audit group."
  type        = number
  default     = 30

  validation {
    condition     = contains([7, 14, 30, 60, 90], var.cloudwatch_log_retention_days)
    error_message = "Use 7, 14, 30, 60, or 90 days."
  }
}
