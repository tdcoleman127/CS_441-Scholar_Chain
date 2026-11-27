# aws runtime mode infrastructure (Phase 15 plan 8): embedding queue and DLQ, worker autoscaling on
# backlog per task, Container Insights, the release-loader family and role, worker IAM additions,
# and the Neptune bulk-loader grant. runtime_mode itself stays as configured (Plan 9 switches it).
# Mocked AWS provider only: no credentials, no AWS call, no backend. Plan runs plus mocked-apply runs
# (in-memory test state, discarded at the end).
# Run from infra/terraform/envs/dev: terraform init -backend=false, then terraform test.

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json          = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Deny\",\"Action\":\"none:None\",\"Resource\":\"*\"}]}"
      minified_json = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Deny\",\"Action\":\"none:None\",\"Resource\":\"*\"}]}"
    }
  }
  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "000000000000"
      arn        = "arn:aws:iam::000000000000:user/mock"
      user_id    = "MOCKUSERID"
    }
  }
  override_data {
    target = data.aws_partition.current
    values = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }
  override_data {
    target = data.aws_elb_service_account.current
    values = {
      arn = "arn:aws:iam::000000000000:root"
    }
  }
  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:us-east-1:000000000000:key/00000000-0000-0000-0000-000000000000"
      key_id = "00000000-0000-0000-0000-000000000000"
    }
  }
  mock_resource "aws_s3_bucket" {
    defaults = {
      arn = "arn:aws:s3:::mock-curated"
    }
  }
  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::000000000000:role/mock"
    }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:000000000000:log-group:mock"
    }
  }
  mock_resource "aws_sqs_queue" {
    defaults = {
      arn = "arn:aws:sqs:us-east-1:000000000000:mock"
      url = "https://sqs.us-east-1.amazonaws.com/000000000000/mock"
    }
  }
  mock_resource "aws_sns_topic" {
    defaults = {
      arn = "arn:aws:sns:us-east-1:000000000000:mock"
    }
  }
  mock_resource "aws_sfn_state_machine" {
    defaults = {
      arn = "arn:aws:states:us-east-1:000000000000:stateMachine:mock"
    }
  }
  mock_resource "aws_secretsmanager_secret" {
    defaults = {
      arn = "arn:aws:secretsmanager:us-east-1:000000000000:secret:scholarchain/dev/api-key-digests-AbCdEf"
    }
  }
  mock_resource "aws_lb" {
    defaults = {
      arn        = "arn:aws:elasticloadbalancing:us-east-1:000000000000:loadbalancer/app/scholarchain-dev-api/0123456789abcdef"
      arn_suffix = "app/scholarchain-dev-api/0123456789abcdef"
    }
  }
  mock_resource "aws_lb_target_group" {
    defaults = {
      arn        = "arn:aws:elasticloadbalancing:us-east-1:000000000000:targetgroup/scholarchain-dev-api/0123456789abcdef"
      arn_suffix = "targetgroup/scholarchain-dev-api/0123456789abcdef"
    }
  }
  mock_resource "aws_lb_listener" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:us-east-1:000000000000:listener/app/scholarchain-dev-api/0123456789abcdef/0123456789abcdef"
    }
  }
  mock_resource "aws_ecs_cluster" {
    defaults = {
      arn = "arn:aws:ecs:us-east-1:000000000000:cluster/scholarchain-dev"
    }
  }
  mock_resource "aws_ecs_task_definition" {
    defaults = {
      arn = "arn:aws:ecs:us-east-1:000000000000:task-definition/mock:1"
    }
  }
  mock_resource "aws_ecr_repository" {
    defaults = {
      arn            = "arn:aws:ecr:us-east-1:000000000000:repository/scholarchain-dev-services"
      repository_url = "000000000000.dkr.ecr.us-east-1.amazonaws.com/scholarchain-dev-services"
    }
  }
}

variables {
  budget_notification_emails = ["budget-alerts@example.invalid"]
}

# Runtime-on values for the autoscaling runs (dummy, same shapes as dev.tfvars.example).
run "defaults_add_queue_but_no_scaling" {
  command = plan

  assert {
    condition     = module.runtime.container_insights == "disabled"
    error_message = "Container Insights must stay disabled by default (cost toggle)."
  }
  assert {
    condition     = module.runtime.worker_autoscaling.targets == 0
    error_message = "No autoscaling target by default."
  }
  assert {
    condition     = module.runtime.release_loader_task_definition_count == 0
    error_message = "No release-loader task definition without image_tag and release_loader_command."
  }
  assert {
    condition     = var.interface_endpoints.sqs == false
    error_message = "The SQS interface endpoint must default to off."
  }
}

run "embedding_queue_redrive_is_three" {
  command = apply

  assert {
    condition     = module.workflow.embedding_queue.redrive.maxReceiveCount == 3
    error_message = "The embedding queue must move a message to its DLQ after 3 receives (human decision)."
  }
  assert {
    condition     = module.workflow.embedding_queue.name == "scholarchain-dev-embedding" && module.workflow.embedding_queue.dlq_name == "scholarchain-dev-embedding-dlq"
    error_message = "Embedding queue names must match envs/dev/locals.tf (IAM is built from them)."
  }
}

run "iam_worker_and_release_loader" {
  command = apply

  assert {
    condition     = module.iam.aws_mode_statements.worker["ConsumeEmbeddingWork"].resources == tolist(["arn:aws:sqs:us-east-1:000000000000:scholarchain-dev-embedding"])
    error_message = "The worker consumes only the embedding queue in the new statement."
  }
  assert {
    condition     = module.iam.aws_mode_statements.worker["ConsumeEmbeddingWork"].actions == tolist(["sqs:ChangeMessageVisibility", "sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"])
    error_message = "Worker queue actions must be exactly the consumer set."
  }
  assert {
    condition     = module.iam.aws_mode_statements.worker["WriteVectors"].actions == tolist(["s3vectors:PutVectors"]) && length(module.iam.aws_mode_statements.worker["WriteVectors"].resources) == 5
    error_message = "The worker may PutVectors on the five project indexes only."
  }
  assert {
    condition     = module.iam.aws_mode_statements.worker["WriteSemanticContext"].resources == tolist(["arn:aws:s3:::mock-curated/semantic-context/*"])
    error_message = "The worker writes S3 only under semantic-context/."
  }
  assert {
    condition = sort(keys(module.iam.aws_mode_statements.release_loader)) == sort([
      "ListReleaseInputsAndOutputs", "ReadSparkRelease", "WriteReleaseExportsAndManifest", "LoadTables", "EnqueueEmbeddingWork", "DataKeyViaServices",
    ])
    error_message = "The release-loader role must have exactly the six reviewed statements."
  }
  assert {
    condition = alltrue([for s in values(module.iam.aws_mode_statements.release_loader) : alltrue([for a in s.actions :
    !startswith(a, "bedrock:") && !startswith(a, "s3vectors:") && !startswith(a, "iam:") && !startswith(a, "secretsmanager:")])])
    error_message = "The release loader gets no Bedrock, S3 Vectors, IAM, or Secrets Manager action."
  }
  assert {
    condition     = module.iam.aws_mode_statements.release_loader["WriteReleaseExportsAndManifest"].resources == tolist(["arn:aws:s3:::mock-curated/graph/*", "arn:aws:s3:::mock-curated/run-manifests/*"])
    error_message = "The release loader writes S3 only under graph/ and run-manifests/."
  }
  assert {
    condition     = module.iam.aws_mode_statements.release_loader["EnqueueEmbeddingWork"].actions == tolist(["sqs:GetQueueAttributes", "sqs:SendMessage"])
    error_message = "The release loader only produces to the embedding queue."
  }
}

run "release_loader_family_and_environment" {
  command = plan

  variables {
    image_tag              = "0123456789abcdef0123456789abcdef01234567"
    release_loader_command = ["load-release"]
  }

  assert {
    condition     = module.runtime.release_loader_task_definition_count == 1
    error_message = "With image_tag and release_loader_command set, the release-loader family is registered."
  }
  assert {
    condition = alltrue([for k in ["SCHOLARCHAIN_EMBEDDING_QUEUE_URL", "SCHOLARCHAIN_NEPTUNE_ENDPOINT", "SCHOLARCHAIN_NEPTUNE_LOADER_ROLE_ARN", "SCHOLARCHAIN_CURATED_BUCKET"] :
    contains(module.runtime.family_environment_keys["release_loader"], k)])
    error_message = "The release loader gets the shared environment plus the queue URL, writer endpoint, and loader role ARN."
  }
  assert {
    condition     = contains(module.runtime.family_environment_keys["worker"], "SCHOLARCHAIN_EMBEDDING_QUEUE_URL")
    error_message = "The worker gets the embedding queue URL."
  }
  assert {
    condition = (!contains(module.runtime.family_environment_keys["api"], "SCHOLARCHAIN_EMBEDDING_QUEUE_URL") &&
    !contains(module.runtime.family_environment_keys["api"], "SCHOLARCHAIN_NEPTUNE_LOADER_ROLE_ARN"))
    error_message = "The api environment must not change in this bundle."
  }
  assert {
    condition     = length(module.runtime.family_environment_keys["release_loader"]) == length(distinct(module.runtime.family_environment_keys["release_loader"]))
    error_message = "No duplicate environment names (family additions override, never repeat)."
  }
}

run "neptune_loader_grant" {
  command = plan

  variables {
    enable_neptune = true
  }

  assert {
    condition     = module.neptune[0].loader_invoker_roles == tolist(["release_loader"])
    error_message = "Only the release-loader role gets the bulk-loader grant."
  }
}

run "worker_autoscaling_on" {
  command = apply

  variables {
    enable_runtime            = true
    image_tag                 = "0123456789abcdef0123456789abcdef01234567"
    release_run_id            = "run:v1:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    enable_container_insights = true
    enable_worker_autoscaling = true
    worker_desired_count      = 1
    interface_endpoints = {
      ecr_api         = true
      ecr_dkr         = true
      logs            = true
      secretsmanager  = true
      bedrock_runtime = true
      s3vectors       = true
      sqs             = true
    }
    runtime_algorithm_env = {
      SCHOLARCHAIN_ER_POLICY_VERSION       = "p"
      SCHOLARCHAIN_ER_AUTO_MATCH_THRESHOLD = "0.9"
      SCHOLARCHAIN_ER_REVIEW_THRESHOLD     = "0.7"
      SCHOLARCHAIN_GRAPH_WINDOW_START_YEAR = "2000"
      SCHOLARCHAIN_GRAPH_WINDOW_END_YEAR   = "2024"
      SCHOLARCHAIN_GRAPH_POLICY_VERSION    = "g"
      SCHOLARCHAIN_BRIDGE_ALGORITHM        = "b"
      SCHOLARCHAIN_BRIDGE_MAX_ITERATIONS   = "10"
      SCHOLARCHAIN_BRIDGE_MIN_EDGE_WEIGHT  = "1.0"
    }
  }

  assert {
    condition     = module.runtime.container_insights == "enabled"
    error_message = "enable_container_insights must set containerInsights = enabled."
  }
  assert {
    condition     = module.runtime.worker_autoscaling.targets == 1 && module.runtime.worker_autoscaling.min_capacity == 1 && module.runtime.worker_autoscaling.max_capacity == 3
    error_message = "One worker scalable target, min 1 (backlog per task has no divisor at 0), max 3 (dev cap)."
  }
  assert {
    condition     = module.runtime.worker_autoscaling.policy_type == "TargetTrackingScaling" && module.runtime.worker_autoscaling.target_value == 10
    error_message = "Target tracking with the default backlog-per-task target 10."
  }
  assert {
    condition     = module.runtime.worker_autoscaling.expression == "m1 / m2"
    error_message = "The tracked metric must be queue depth divided by running tasks."
  }
  assert {
    condition     = module.runtime.worker_autoscaling.queue_dimension == "scholarchain-dev-embedding"
    error_message = "Scaling must track the embedding queue."
  }
  assert {
    condition     = module.runtime.worker_autoscaling.task_dimensions == tolist(["ClusterName", "ServiceName"])
    error_message = "RunningTaskCount must be per service (ClusterName and ServiceName)."
  }
}

run "autoscaling_without_container_insights_rejected" {
  command = plan

  variables {
    enable_worker_autoscaling = true
    worker_desired_count      = 1
  }

  expect_failures = [var.enable_worker_autoscaling]
}

run "autoscaling_ceiling_four_rejected" {
  command = plan

  variables {
    worker_autoscaling_max_capacity = 4
  }

  expect_failures = [var.worker_autoscaling_max_capacity]
}
