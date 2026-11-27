# ScholarChain workflow and messaging.
#
# SQS: the jobs queue (API enqueues with sqs:SendMessage, the worker consumes) and its DLQ, both
# SSE-KMS with the project CMK, bounded maxReceiveCount.
#
# Step Functions: scholarchain-<env>-pipeline. One execution is one bounded pipeline run on one
# transient EMR cluster (decisions D5, D6):
#
#   ValidateInput   refuses an empty step list or more than emr_max_steps steps
#   CreateCluster   elasticmapreduce:createCluster.sync (RunJobFlow). On failure: FindStartingCluster
#                   (aws-sdk:emr:listClusters, created after the execution start, non-terminal) and
#                   TerminateStartingCluster (terminate the match on <prefix>-pipeline-<execution name>).
#                   Hadoop + Spark, emr_release_label,
#                   On-Demand primary + small On-Demand core group, no task group, no Spot,
#                   KeepJobFlowAliveWhenNoSteps (steps are added next), auto-termination idle
#                   timeout as the backstop, LogUri s3://<logs>/logs/emr/, data subnet, the three
#                   EMR security groups, the emr-instance profile, Tags incl. scholarchain:environment
#   RunSteps        Map, MaxConcurrency 1: addStep.sync per input step, ActionOnFailure CONTINUE,
#                   per-step timeout; the first failure stops the Map
#   TerminateCluster  terminateCluster.sync, always: on success and on any failure (Catch States.ALL)
#   RunEmbeddingIngestion (optional, only when embedding_ingestion_enabled and the input asks)
#
# Execution input contract (scripts/run-bounded-pipeline.sh builds it; part C):
#   {
#     "runId": "run:v1:<64 hex>",
#     "steps": [ { "Name": "<step name>",
#                  "HadoopJarStep": { "Jar": "s3://.../<git sha>/....jar" | "command-runner.jar",
#                                     "MainClass": "<class>" (optional), "Args": [ ... ] } } ],
#     "runEmbeddingIngestion": false,           (optional)
#     "sparkScala213Bootstrap": false           (optional; true = CreateClusterSparkScala213, the
#                                                same cluster plus the Spark Scala 2.13 bootstrap
#                                                action; refused when the bootstrap is not configured)
#   }
#
# No state-machine-level TimeoutSeconds on purpose: an execution timeout skips the Catch, so the
# cluster would only stop at the idle backstop. Every Task has its own timeout instead, and a
# timeout is caught and terminates the cluster.

terraform {
  required_version = ">= 1.10.0, < 2.0.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.73.0, < 7.0.0"
    }
  }
}

# ---- SQS -----------------------------------------------------------------------------------------

resource "aws_sqs_queue" "jobs_dlq" {
  name                              = var.sqs_jobs_dlq_name
  message_retention_seconds         = 1209600
  kms_master_key_id                 = var.kms_key_arn
  kms_data_key_reuse_period_seconds = 3600
}

resource "aws_sqs_queue" "jobs" {
  name                              = var.sqs_jobs_queue_name
  visibility_timeout_seconds        = var.jobs_visibility_timeout_seconds
  message_retention_seconds         = 345600
  receive_wait_time_seconds         = 20
  kms_master_key_id                 = var.kms_key_arn
  kms_data_key_reuse_period_seconds = 3600

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.jobs_dlq.arn
    maxReceiveCount     = var.jobs_max_receive_count
  })
}

resource "aws_sqs_queue_redrive_allow_policy" "jobs_dlq" {
  queue_url = aws_sqs_queue.jobs_dlq.id
  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.jobs.arn]
  })
}

# Phase 15 plan 8 (aws mode, experiment C): embedding work items. Producer: the release-loader
# one-off task (sqs:SendMessage). Consumer: the worker service (Receive/Delete/ChangeVisibility),
# autoscaled on backlog per task (modules/runtime). A message that fails 3 deliveries moves to the DLQ
# (human decision maxReceiveCount 3). SSE-KMS with the project CMK, like the jobs queue.
resource "aws_sqs_queue" "embedding_dlq" {
  name                              = var.sqs_embedding_dlq_name
  message_retention_seconds         = 1209600
  kms_master_key_id                 = var.kms_key_arn
  kms_data_key_reuse_period_seconds = 3600
}

resource "aws_sqs_queue" "embedding" {
  name                              = var.sqs_embedding_queue_name
  visibility_timeout_seconds        = var.embedding_visibility_timeout_seconds
  message_retention_seconds         = 345600
  receive_wait_time_seconds         = 20
  kms_master_key_id                 = var.kms_key_arn
  kms_data_key_reuse_period_seconds = 3600

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.embedding_dlq.arn
    maxReceiveCount     = var.embedding_max_receive_count
  })
}

resource "aws_sqs_queue_redrive_allow_policy" "embedding_dlq" {
  queue_url = aws_sqs_queue.embedding_dlq.id
  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.embedding.arn]
  })
}

# ---- Spark Scala 2.13 bootstrap script (Phase 15 plan 8) -----------------------------------------
# Terraform owns the bootstrap script content; the human uploads only the Apache tarball. Created
# only when spark_scala213.dist_sha512 is set.
resource "aws_s3_object" "spark_bootstrap" {
  count        = local.spark_scala213_enabled ? 1 : 0
  bucket       = var.spark_scala213.artifacts_bucket
  key          = local.spark_bootstrap_key
  source       = "${path.module}/files/bootstrap-spark-scala213.sh"
  source_hash  = filemd5("${path.module}/files/bootstrap-spark-scala213.sh")
  content_type = "text/x-shellscript"
}

# ---- Step Functions log group --------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "pipeline" {
  #checkov:skip=CKV_AWS_338:Dev log retention is bounded by log_retention_days (default 30) to fit the USD 25 budget.
  name              = var.pipeline_log_group_name
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

# ---- State machine -------------------------------------------------------------------------------

locals {
  # Phase 15 repair (run A attempt 3: "Service role scholarchain-dev-emr-service has insufficient EC2
  # permissions"; CloudTrail: ec2:RunInstances on instance/* denied). AmazonEMRServicePolicy_v2 allows
  # RunInstances/CreateFleet on instance/* and volume/*, and CreateNetworkInterface for the private-subnet
  # service ENI, only with aws:RequestTag/for-use-with-amazon-emr-managed-policies = true. EMR
  # Management Guide, "Amazon EMR managed policies", "Tagging resources to use managed policies": pass
  # this user tag when you provision the cluster; EMR propagates it to the ENIs, instances, EBS volumes,
  # and launch templates it creates.
  emr_cluster_tags = merge(var.required_tags, { "for-use-with-amazon-emr-managed-policies" = "true" })
  emr_tags         = [for k in sort(keys(local.emr_cluster_tags)) : { Key = k, Value = local.emr_cluster_tags[k] }]

  # Managed scaling only when the ceiling exceeds the fixed core size (default: equal, fixed size).
  # Phase 15 D1: the limits count core and task nodes only; the primary node is never part of them
  # (EMR Management Guide, "Using managed scaling in Amazon EMR", Managed scaling parameters: "The
  # limit only applies to the core and task nodes"). No task group exists, so Max = MaxOnDemand =
  # MaxCore = the core ceiling (scale core nodes only, On-Demand only, no Spot).
  managed_scaling_compute_limits = {
    UnitType                     = "Instances"
    MinimumCapacityUnits         = var.emr_core_instance_count
    MaximumCapacityUnits         = var.emr_core_max_instance_count
    MaximumOnDemandCapacityUnits = var.emr_core_max_instance_count
    MaximumCoreCapacityUnits     = var.emr_core_max_instance_count
  }
  managed_scaling_enabled = var.emr_core_max_instance_count > var.emr_core_instance_count
  managed_scaling = jsondecode(local.managed_scaling_enabled ? jsonencode({
    ManagedScalingPolicy = { ComputeLimits = local.managed_scaling_compute_limits }
  }) : "{}")

  create_cluster_parameters = merge({
    "Name.$"             = "States.Format('${var.name_prefix}-pipeline-{}', $$.Execution.Name)"
    ReleaseLabel         = var.emr_release_label
    Applications         = [{ Name = "Hadoop" }, { Name = "Spark" }]
    ServiceRole          = var.emr_service_role_name
    JobFlowRole          = var.emr_instance_profile_name
    LogUri               = var.emr_log_uri
    VisibleToAllUsers    = true
    StepConcurrencyLevel = 1
    AutoTerminationPolicy = {
      IdleTimeout = var.emr_idle_timeout_seconds
    }
    Instances = {
      Ec2SubnetId                   = var.emr_subnet_id
      EmrManagedMasterSecurityGroup = var.emr_security_group_ids["emr_primary"]
      EmrManagedSlaveSecurityGroup  = var.emr_security_group_ids["emr_core"]
      ServiceAccessSecurityGroup    = var.emr_security_group_ids["emr_service_access"]
      KeepJobFlowAliveWhenNoSteps   = true
      TerminationProtected          = false
      InstanceGroups = [
        {
          Name          = "primary"
          InstanceRole  = "MASTER"
          Market        = "ON_DEMAND"
          InstanceType  = var.emr_instance_type
          InstanceCount = 1
        },
        {
          Name          = "core"
          InstanceRole  = "CORE"
          Market        = "ON_DEMAND"
          InstanceType  = var.emr_instance_type
          InstanceCount = var.emr_core_instance_count
        },
      ]
    }
    Tags = local.emr_tags
  }, local.managed_scaling)

  # Phase 15 plan 8: Spark Scala 2.13 distribution. EMR Management Guide, "Create bootstrap actions to
  # install additional software": bootstrap actions run on every node after launch and before EMR
  # installs the applications, as the hadoop user (sudo for root), and also on nodes added later; a
  # nonzero exit fails the node. Only the Spark stages ask for this path (sparkScala213Bootstrap);
  # the Hadoop stage keeps the plain CreateCluster (no download, no change).
  spark_scala213_enabled = var.spark_scala213.dist_sha512 != ""
  spark_bootstrap_key    = "artifacts/spark-dist/bootstrap-spark-scala213.sh"
  spark_dist_uri         = "s3://${var.spark_scala213.artifacts_bucket}/${var.spark_scala213.dist_key}"
  spark_bootstrap_uri    = "s3://${var.spark_scala213.artifacts_bucket}/${local.spark_bootstrap_key}"
  spark_bootstrap_actions = [{
    Name = "scholarchain-spark-scala213"
    ScriptBootstrapAction = {
      Path = local.spark_bootstrap_uri
      Args = [local.spark_dist_uri, var.spark_scala213.dist_sha512, var.spark_scala213.region]
    }
  }]
  create_cluster_parameters_spark213 = merge(local.create_cluster_parameters, {
    BootstrapActions = local.spark_bootstrap_actions
  })

  # ValidateInput rule for sparkScala213Bootstrap = true: the bootstrap path when enabled, otherwise a
  # refusal before any cluster exists (fail closed, no cost).
  spark_bootstrap_choice = {
    And = [
      { Variable = "$.sparkScala213Bootstrap", IsPresent = true },
      { Variable = "$.sparkScala213Bootstrap", BooleanEquals = true },
    ]
    Next = local.spark_scala213_enabled ? "CreateClusterSparkScala213" : "SparkBootstrapNotConfigured"
  }

  # JSON round trip: the two conditional branches are objects with different attributes.
  spark_bootstrap_states = jsondecode(local.spark_scala213_enabled ? jsonencode({
    CreateClusterSparkScala213 = {
      Type           = "Task"
      Resource       = "arn:aws:states:::elasticmapreduce:createCluster.sync"
      TimeoutSeconds = var.emr_create_timeout_seconds
      Parameters     = local.create_cluster_parameters_spark213
      ResultSelector = { "ClusterId.$" = "$.ClusterId" }
      ResultPath     = "$.cluster"
      Catch          = [{ ErrorEquals = ["States.ALL"], ResultPath = "$.error", Next = "FindStartingCluster" }]
      Next           = "RunSteps"
    }
    }) : jsonencode({
    SparkBootstrapNotConfigured = {
      Type  = "Fail"
      Error = "InvalidPipelineInput"
      Cause = "sparkScala213Bootstrap is true but the Spark Scala 2.13 bootstrap is not configured (spark_scala213_dist_sha512 is empty); no cluster was created."
    }
  }))

  terminate = {
    Type           = "Task"
    Resource       = "arn:aws:states:::elasticmapreduce:terminateCluster.sync"
    Parameters     = { "ClusterId.$" = "$.cluster.ClusterId" }
    ResultPath     = null
    TimeoutSeconds = 1800
    Retry = [{
      ErrorEquals     = ["States.ALL"]
      IntervalSeconds = 30
      MaxAttempts     = 3
      BackoffRate     = 2
    }]
  }

  # JSON round trip: the two conditional branches are objects with different attributes.
  ingestion_states = jsondecode(var.embedding_ingestion_enabled ? jsonencode(local.ingestion_states_enabled) : "{}")

  ingestion_states_enabled = {
    IngestionRequested = {
      Type = "Choice"
      Choices = [{
        And = [
          { Variable = "$.runEmbeddingIngestion", IsPresent = true },
          { Variable = "$.runEmbeddingIngestion", BooleanEquals = true },
        ]
        Next = "RunEmbeddingIngestion"
      }]
      Default = "PipelineSucceeded"
    }
    RunEmbeddingIngestion = {
      Type           = "Task"
      Resource       = "arn:aws:states:::ecs:runTask.sync"
      TimeoutSeconds = var.ingestion_timeout_seconds
      Parameters = {
        Cluster        = var.ecs_cluster_arn
        TaskDefinition = var.embedding_ingestion_family
        LaunchType     = "FARGATE"
        NetworkConfiguration = {
          AwsvpcConfiguration = {
            Subnets        = var.ingestion_subnet_ids
            SecurityGroups = [var.ingestion_security_group_id]
            AssignPublicIp = "DISABLED"
          }
        }
        Overrides = {
          ContainerOverrides = [{
            Name        = "embedding-ingestion"
            Environment = [{ Name = "SCHOLARCHAIN_RELEASE_RUN_ID", "Value.$" = "$.runId" }]
          }]
        }
      }
      ResultPath = null
      Catch      = [{ ErrorEquals = ["States.ALL"], ResultPath = "$.error", Next = "IngestionFailed" }]
      Next       = "PipelineSucceeded"
    }
    IngestionFailed = {
      Type  = "Fail"
      Error = "EmbeddingIngestionFailed"
      Cause = "The EMR cluster was terminated; the embedding-ingestion task failed or timed out."
    }
  }

  definition = {
    Comment = "Bounded ScholarChain pipeline run on a transient EMR cluster (terminated on every path)."
    StartAt = "ValidateInput"
    States = merge({
      ValidateInput = {
        Type = "Choice"
        Choices = [
          { Variable = "$.steps[0]", IsPresent = false, Next = "InvalidInput" },
          { Variable = "$.steps[${var.emr_max_steps}]", IsPresent = true, Next = "InvalidInput" },
          local.spark_bootstrap_choice,
        ]
        Default = "CreateCluster"
      }
      InvalidInput = {
        Type  = "Fail"
        Error = "InvalidPipelineInput"
        Cause = "steps must hold 1..${var.emr_max_steps} entries; no cluster was created."
      }
      CreateCluster = {
        Type           = "Task"
        Resource       = "arn:aws:states:::elasticmapreduce:createCluster.sync"
        TimeoutSeconds = var.emr_create_timeout_seconds
        Parameters     = local.create_cluster_parameters
        ResultSelector = { "ClusterId.$" = "$.ClusterId" }
        ResultPath     = "$.cluster"
        Catch          = [{ ErrorEquals = ["States.ALL"], ResultPath = "$.error", Next = "FindStartingCluster" }]
        Next           = "RunSteps"
      }
      # Review finding R1-F6: createCluster.sync can fail or time out after RunJobFlow returned, while
      # the cluster is still starting, and the Catch has no ClusterId. Look the cluster up by its
      # deterministic name (created after this execution started, in a non-terminal state) and
      # terminate every match. TerminateJobFlows keeps the environment ResourceTag condition, so only
      # this environment's tagged clusters can be terminated.
      FindStartingCluster = {
        Type     = "Task"
        Resource = "arn:aws:states:::aws-sdk:emr:listClusters"
        Parameters = {
          "CreatedAfter.$" = "$$.Execution.StartTime"
          ClusterStates    = ["STARTING", "BOOTSTRAPPING", "RUNNING", "WAITING"]
        }
        ResultSelector = { "Clusters.$" = "$.Clusters" }
        ResultPath     = "$.orphanLookup"
        TimeoutSeconds = 120
        Retry = [{
          ErrorEquals     = ["States.ALL"]
          IntervalSeconds = 10
          MaxAttempts     = 3
          BackoffRate     = 2
        }]
        Catch = [{ ErrorEquals = ["States.ALL"], ResultPath = "$.cleanupError", Next = "ClusterCleanupFailed" }]
        Next  = "TerminateStartingCluster"
      }
      TerminateStartingCluster = {
        Type           = "Map"
        ItemsPath      = "$.orphanLookup.Clusters"
        MaxConcurrency = 1
        ItemSelector = {
          "Id.$"           = "$$.Map.Item.Value.Id"
          "Name.$"         = "$$.Map.Item.Value.Name"
          "ExpectedName.$" = "States.Format('${var.name_prefix}-pipeline-{}', $$.Execution.Name)"
        }
        ItemProcessor = {
          ProcessorConfig = { Mode = "INLINE" }
          StartAt         = "IsThisRunsCluster"
          States = {
            IsThisRunsCluster = {
              Type    = "Choice"
              Choices = [{ Variable = "$.Name", StringEqualsPath = "$.ExpectedName", Next = "TerminateStarting" }]
              Default = "NotThisRunsCluster"
            }
            NotThisRunsCluster = {
              Type = "Succeed"
            }
            TerminateStarting = {
              Type           = "Task"
              Resource       = "arn:aws:states:::elasticmapreduce:terminateCluster"
              Parameters     = { "ClusterId.$" = "$.Id" }
              ResultPath     = null
              TimeoutSeconds = 120
              Retry = [{
                ErrorEquals     = ["States.ALL"]
                IntervalSeconds = 30
                MaxAttempts     = 3
                BackoffRate     = 2
              }]
              End = true
            }
          }
        }
        ResultPath = null
        Catch      = [{ ErrorEquals = ["States.ALL"], ResultPath = "$.cleanupError", Next = "ClusterCleanupFailed" }]
        Next       = "ClusterFailed"
      }
      ClusterCleanupFailed = {
        Type  = "Fail"
        Error = "ClusterCreationFailed"
        Cause = "RunJobFlow failed or timed out, and the lookup or termination of a still-starting cluster failed after retries. The idle timeout is the backstop. A human must check for a cluster named <prefix>-pipeline-<execution name>."
      }
      ClusterFailed = {
        Type  = "Fail"
        Error = "ClusterCreationFailed"
        Cause = "RunJobFlow failed or timed out. Any still-starting cluster of this execution was found by name and termination was requested; the idle timeout is the backstop."
      }
      RunSteps = {
        Type           = "Map"
        ItemsPath      = "$.steps"
        MaxConcurrency = 1
        ItemSelector = {
          "ClusterId.$" = "$.cluster.ClusterId"
          "Step.$"      = "$$.Map.Item.Value"
        }
        ItemProcessor = {
          ProcessorConfig = { Mode = "INLINE" }
          StartAt         = "AddStep"
          States = {
            AddStep = {
              Type           = "Task"
              Resource       = "arn:aws:states:::elasticmapreduce:addStep.sync"
              TimeoutSeconds = var.emr_step_timeout_seconds
              Parameters = {
                "ClusterId.$" = "$.ClusterId"
                Step = {
                  "Name.$"          = "$.Step.Name"
                  ActionOnFailure   = "CONTINUE"
                  "HadoopJarStep.$" = "$.Step.HadoopJarStep"
                }
              }
              ResultSelector = { "StepId.$" = "$.Step.Id", "State.$" = "$.Step.Status.State" }
              End            = true
            }
          }
        }
        ResultPath = "$.stepResults"
        Catch      = [{ ErrorEquals = ["States.ALL"], ResultPath = "$.error", Next = "TerminateClusterAfterFailure" }]
        Next       = "TerminateCluster"
      }
      TerminateCluster = merge(local.terminate, {
        Catch = [{ ErrorEquals = ["States.ALL"], ResultPath = "$.terminateError", Next = "TerminateFailed" }]
        Next  = var.embedding_ingestion_enabled ? "IngestionRequested" : "PipelineSucceeded"
      })
      TerminateClusterAfterFailure = merge(local.terminate, {
        Catch = [{ ErrorEquals = ["States.ALL"], ResultPath = "$.terminateError", Next = "TerminateFailed" }]
        Next  = "PipelineFailed"
      })
      TerminateFailed = {
        Type  = "Fail"
        Error = "ClusterTerminationFailed"
        Cause = "TerminateJobFlows failed after retries; the idle timeout is the backstop. A human must check the cluster."
      }
      PipelineFailed = {
        Type  = "Fail"
        Error = "PipelineStepFailed"
        Cause = "An EMR step failed or timed out; the cluster was terminated."
      }
      PipelineSucceeded = {
        Type = "Succeed"
      }
    }, local.ingestion_states, local.spark_bootstrap_states)
  }
}

resource "aws_sfn_state_machine" "pipeline" {
  #checkov:skip=CKV_AWS_284:X-Ray tracing needs extra IAM and adds cost; execution history and ALL-level logs cover the bounded dev pipeline.
  name     = var.state_machine_name
  role_arn = var.step_functions_role_arn
  type     = "STANDARD"

  definition = jsonencode(local.definition)

  logging_configuration {
    log_destination        = "${aws_cloudwatch_log_group.pipeline.arn}:*"
    include_execution_data = true
    level                  = "ALL"
  }

  # Execution data is encrypted with the AWS-owned Step Functions key. A CMK here would need a new
  # kms grant on the Step Functions role; the input holds only S3 URIs, class names, and a run ID.
}

output "state_machine_arn" {
  value = aws_sfn_state_machine.pipeline.arn
}

output "jobs_queue_url" {
  value = aws_sqs_queue.jobs.url
}

output "jobs_queue_arn" {
  value = aws_sqs_queue.jobs.arn
}

output "jobs_dlq_name" {
  value = aws_sqs_queue.jobs_dlq.name
}

output "jobs_queue_name" {
  value = aws_sqs_queue.jobs.name
}

output "embedding_queue" {
  description = "Embedding work-item queue (aws mode). redrive is read back from the queue resource (tests)."
  value = {
    url      = aws_sqs_queue.embedding.url
    arn      = aws_sqs_queue.embedding.arn
    name     = aws_sqs_queue.embedding.name
    dlq_name = aws_sqs_queue.embedding_dlq.name
    redrive  = jsondecode(aws_sqs_queue.embedding.redrive_policy)
  }
}

# Spark Scala 2.13 bootstrap (null when disabled). scripts/run-bounded-pipeline.sh reads dist_uri as
# SCHOLARCHAIN_SPARK_DIST_URI and checks that the deployed definition carries the same URI.
output "spark_scala213" {
  value = local.spark_scala213_enabled ? {
    dist_uri          = local.spark_dist_uri
    bootstrap_uri     = local.spark_bootstrap_uri
    bootstrap_objects = length(aws_s3_object.spark_bootstrap)
  } : null
}

output "pipeline_log_group_arn" {
  value = aws_cloudwatch_log_group.pipeline.arn
}

# The ManagedScalingPolicy the CreateCluster task sends (null when the core size is fixed). Used by
# envs/dev/tests/workflow_scaling.tftest.hcl and the pipeline output.
output "managed_scaling_policy" {
  value = local.managed_scaling_enabled ? { ComputeLimits = local.managed_scaling_compute_limits } : null
}

# The deployed definition JSON, so tests can check what CreateCluster actually sends (repair F3a).
output "state_machine_definition" {
  value = aws_sfn_state_machine.pipeline.definition
}
