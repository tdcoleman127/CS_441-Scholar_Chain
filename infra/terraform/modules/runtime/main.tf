# ScholarChain runtime compute (decisions D8, D11, D12).
#
#   ECR   one repository, immutable Git-SHA tags, scan on push, CMK encryption, lifecycle policy.
#   ECS   one cluster; task definitions for the api, worker, and embedding-ingestion families, all
#         from the one services image (docker/services/Dockerfile). Registered only once image_tag
#         holds a Git SHA. deploy.sh registers later revisions, so the services ignore task_definition
#         drift.
#   ALB   the only public component: HTTP listener in dev (D12), forwarding to the API tasks in the
#         private app subnets (target type ip). API-key authentication stays on in the service.
#   Services  api and worker, created only when enable_runtime is true, desired count 0 or 1.
#   Phase 15 plan 8: optional Container Insights; optional worker autoscaling (min 1, max <= 3) on
#         embedding-queue backlog per task; a release-loader task family (one-off, ecs run-task by
#         the human), registered only when release_loader_command is set.
#
# No internal service discovery: the API composes rag in-process and the worker reaches nothing but
# AWS APIs and the SQS queue, so no service calls another by name (modules/services Main.scala).

terraform {
  required_version = ">= 1.10.0, < 2.0.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.73.0, < 7.0.0"
    }
  }
}

locals {
  create_task_definitions = var.image_tag != ""
  image                   = "${aws_ecr_repository.this.repository_url}:${var.image_tag}"

  # Shared environment plus the family's additions (Phase 15 plan 8), sorted by name. A family with
  # no additions gets exactly the shared list (the api task definition is unchanged).
  family_env_maps = {
    for f in ["api", "worker", "embedding_ingestion", "release_loader"] :
    f => merge(var.container_environment, lookup(var.family_environment, f, {}))
  }
  family_environment = {
    for f, m in local.family_env_maps : f => [for k in sort(keys(m)) : { name = k, value = m[k] }]
  }
  secrets = [{ name = "SCHOLARCHAIN_API_KEYS", valueFrom = var.api_key_secret_arn }]

  # The release-loader family is registered only with a command (no loader entrypoint exists yet).
  task_definition_families = {
    for k, v in var.ecs_task_families : k => v if k != "release_loader" || length(var.release_loader_command) > 0
  }

  # /tmp on a task-scoped ephemeral volume so the root file system stays read-only.
  tmp_mount = [{ sourceVolume = "tmp", containerPath = "/tmp", readOnly = false }]

  containers = {
    api = {
      name                   = "api"
      image                  = local.image
      essential              = true
      readonlyRootFilesystem = true
      environment            = concat(local.family_environment["api"], [{ name = "SCHOLARCHAIN_SVC_PORT", value = tostring(var.service_port) }])
      secrets                = local.secrets
      portMappings           = [{ containerPort = var.service_port, protocol = "tcp" }]
      mountPoints            = local.tmp_mount
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.ecs["api"].name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "api"
        }
      }
    }
    # Phase 15 plan 8: worker_command overrides the image command once a worker entrypoint exists
    # (empty: the image default, unchanged).
    worker = merge(
      {
        name                   = "worker"
        image                  = local.image
        essential              = true
        readonlyRootFilesystem = true
        environment            = local.family_environment["worker"]
        secrets                = local.secrets
        mountPoints            = local.tmp_mount
        logConfiguration = {
          logDriver = "awslogs"
          options = {
            "awslogs-group"         = aws_cloudwatch_log_group.ecs["worker"].name
            "awslogs-region"        = var.region
            "awslogs-stream-prefix" = "worker"
          }
        }
      },
      length(var.worker_command) > 0 ? { command = var.worker_command } : {}
    )
    embedding_ingestion = merge(
      {
        name                   = "embedding-ingestion"
        image                  = local.image
        essential              = true
        readonlyRootFilesystem = true
        environment            = local.family_environment["embedding_ingestion"]
        mountPoints            = local.tmp_mount
        logConfiguration = {
          logDriver = "awslogs"
          options = {
            "awslogs-group"         = aws_cloudwatch_log_group.ecs["embedding_ingestion"].name
            "awslogs-region"        = var.region
            "awslogs-stream-prefix" = "embedding-ingestion"
          }
        }
      },
      length(var.embedding_ingestion_command) > 0 ? { command = var.embedding_ingestion_command } : {}
    )
    # Phase 15 plan 8: one-off loader (ecs run-task by the human). No secrets: it serves no API.
    release_loader = {
      name                   = "release-loader"
      image                  = local.image
      essential              = true
      readonlyRootFilesystem = true
      environment            = local.family_environment["release_loader"]
      mountPoints            = local.tmp_mount
      command                = var.release_loader_command
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.ecs["release_loader"].name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "release-loader"
        }
      }
    }
  }

  task_roles = {
    api                 = var.role_arns["api_task"]
    worker              = var.role_arns["worker_task"]
    embedding_ingestion = var.role_arns["embedding_ingestion"]
    release_loader      = var.role_arns["release_loader"]
  }
}

# ---- ECR -----------------------------------------------------------------------------------------

resource "aws_ecr_repository" "this" {
  name                 = var.ecr_repository_name
  image_tag_mutability = "IMMUTABLE"
  force_delete         = var.data_cleanup_mode

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
    kms_key         = var.kms_key_arn
  }
}

resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name
  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images after 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep the newest ${var.ecr_keep_images} Git-SHA images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.ecr_keep_images
        }
        action = { type = "expire" }
      },
    ]
  })
}

# ---- Logs ----------------------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "ecs" {
  #checkov:skip=CKV_AWS_338:Dev log retention is bounded by log_retention_days (default 30) to fit the USD 25 budget.
  for_each          = var.log_groups
  name              = each.value
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

# ---- ECS -----------------------------------------------------------------------------------------

resource "aws_ecs_cluster" "this" {
  name = var.ecs_cluster_name

  # Phase 15 plan 8: Container Insights is a toggle (enable_container_insights, default false). On,
  # it publishes ECS/ContainerInsights (RunningTaskCount, DesiredTaskCount per service), which worker
  # autoscaling divides by (ECS Developer Guide, "Scale Amazon ECS services based on an Amazon SQS
  # queue": without Container Insights the backlog-per-task expression has no divisor and scaling
  # does not occur). Billed as custom metrics, so it is on only for the experiment window.
  setting {
    #checkov:skip=CKV_AWS_65:Container Insights bills custom metrics; dev turns it on only for the experiment window (enable_container_insights).
    name  = "containerInsights"
    value = var.enable_container_insights ? "enabled" : "disabled"
  }
}

resource "aws_ecs_cluster_capacity_providers" "this" {
  cluster_name       = aws_ecs_cluster.this.name
  capacity_providers = ["FARGATE"]

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }
}

resource "aws_ecs_task_definition" "this" {
  for_each = local.create_task_definitions ? local.task_definition_families : {}

  family                   = each.value
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = tostring(var.task_sizes[each.key].cpu)
  memory                   = tostring(var.task_sizes[each.key].memory)
  execution_role_arn       = var.role_arns["ecs_execution"]
  task_role_arn            = local.task_roles[each.key]
  container_definitions    = jsonencode([local.containers[each.key]])

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  volume {
    name = "tmp"
  }
}

# ---- Public ALB (enable_runtime only) ------------------------------------------------------------

resource "aws_lb" "api" {
  #checkov:skip=CKV2_AWS_28:WAF costs at least USD 5/month plus requests, outside the USD 25 budget; API-key auth and rate limiting are enforced by the service.
  #checkov:skip=CKV_AWS_150:Dev ALB holds no data and is created and removed with the enable_runtime cost toggle (D8); alb_deletion_protection (default false in dev) would block that removal.
  #checkov:skip=CKV2_AWS_20:Decision D12: HTTP only in dev, no certificate, so there is no HTTPS listener to redirect to.
  count = var.enable_runtime ? 1 : 0

  name                       = "${var.name_prefix}-api"
  internal                   = false
  load_balancer_type         = "application"
  security_groups            = [var.security_group_ids["alb"]]
  subnets                    = var.public_subnet_ids
  drop_invalid_header_fields = true
  enable_deletion_protection = var.alb_deletion_protection
  idle_timeout               = 60

  access_logs {
    bucket  = var.logs_bucket_name
    prefix  = "logs/alb"
    enabled = true
  }
}

resource "aws_lb_target_group" "api" {
  #checkov:skip=CKV_AWS_378:Decision D12: no certificate in dev; ALB-to-task traffic stays inside the VPC (private app subnets, SG chained ALB to API only).
  count = var.enable_runtime ? 1 : 0

  name                 = "${var.name_prefix}-api"
  port                 = var.service_port
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = var.vpc_id
  deregistration_delay = 15

  health_check {
    path                = var.health_check_path
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http" {
  #checkov:skip=CKV_AWS_2:Decision D12: HTTP only in dev, no certificate available.
  #checkov:skip=CKV_AWS_103:Decision D12: no TLS listener in dev.
  #checkov:skip=CKV2_AWS_20:Decision D12: no HTTPS listener to redirect to in dev.
  count = var.enable_runtime ? 1 : 0

  load_balancer_arn = aws_lb.api[0].arn
  port              = var.alb_listener_port
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api[0].arn
  }
}

# ---- Services (enable_runtime only) --------------------------------------------------------------

resource "aws_ecs_service" "api" {
  count = var.enable_runtime ? 1 : 0

  name                               = var.ecs_service_names.api
  cluster                            = aws_ecs_cluster.this.id
  task_definition                    = aws_ecs_task_definition.this["api"].arn
  desired_count                      = var.api_desired_count
  launch_type                        = "FARGATE"
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  health_check_grace_period_seconds  = 90
  enable_execute_command             = false
  propagate_tags                     = "SERVICE"

  network_configuration {
    subnets          = var.app_subnet_ids
    security_groups  = [var.security_group_ids["api"]]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.api[0].arn
    container_name   = "api"
    container_port   = var.service_port
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  lifecycle {
    ignore_changes = [task_definition]
  }

  depends_on = [aws_lb_listener.http]
}

resource "aws_ecs_service" "worker" {
  count = var.enable_runtime ? 1 : 0

  name                               = var.ecs_service_names.worker
  cluster                            = aws_ecs_cluster.this.id
  task_definition                    = aws_ecs_task_definition.this["worker"].arn
  desired_count                      = var.worker_desired_count
  launch_type                        = "FARGATE"
  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100
  enable_execute_command             = false
  propagate_tags                     = "SERVICE"

  network_configuration {
    subnets          = var.app_subnet_ids
    security_groups  = [var.security_group_ids["worker"]]
    assign_public_ip = false
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  lifecycle {
    ignore_changes = [task_definition]
  }
}

# ---- Worker autoscaling (Phase 15 plan 8, experiment C, extra X3) --------------------------------
# Target tracking on the embedding queue's backlog per running task, as in the ECS Developer Guide,
# "Scale Amazon ECS services based on an Amazon SQS queue" (m1 = SQS ApproximateNumberOfMessagesVisible
# Sum, m2 = ECS/ContainerInsights RunningTaskCount Average, e1 = m1 / m2). The minimum is 1, not 0:
# with no running task the divisor is 0 and the expression has no value, so target tracking could
# never scale out from zero. Ceiling: worker_autoscaling.max_capacity (dev cap 3). Application Auto
# Scaling creates and owns the two CloudWatch alarms. Desired count drifts from Terraform while it
# scales; worker_desired_count = 1 (the minimum) keeps an idle plan clean.
locals {
  worker_autoscaling_enabled = var.enable_runtime && var.worker_autoscaling.enabled
}

resource "aws_appautoscaling_target" "worker" {
  count              = local.worker_autoscaling_enabled ? 1 : 0
  service_namespace  = "ecs"
  scalable_dimension = "ecs:service:DesiredCount"
  resource_id        = "service/${aws_ecs_cluster.this.name}/${aws_ecs_service.worker[0].name}"
  min_capacity       = 1
  max_capacity       = var.worker_autoscaling.max_capacity
}

resource "aws_appautoscaling_policy" "worker_backlog" {
  count              = local.worker_autoscaling_enabled ? 1 : 0
  name               = "${var.name_prefix}-worker-embedding-backlog-per-task"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.worker[0].service_namespace
  scalable_dimension = aws_appautoscaling_target.worker[0].scalable_dimension
  resource_id        = aws_appautoscaling_target.worker[0].resource_id

  target_tracking_scaling_policy_configuration {
    target_value       = var.worker_autoscaling.backlog_per_task_target
    scale_out_cooldown = 60
    scale_in_cooldown  = 120

    customized_metric_specification {
      metrics {
        id          = "m1"
        label       = "Embedding queue messages visible"
        return_data = false
        metric_stat {
          stat = "Sum"
          metric {
            namespace   = "AWS/SQS"
            metric_name = "ApproximateNumberOfMessagesVisible"
            dimensions {
              name  = "QueueName"
              value = var.worker_autoscaling.queue_name
            }
          }
        }
      }
      metrics {
        id          = "m2"
        label       = "Worker running task count"
        return_data = false
        metric_stat {
          stat = "Average"
          metric {
            namespace   = "ECS/ContainerInsights"
            metric_name = "RunningTaskCount"
            dimensions {
              name  = "ClusterName"
              value = aws_ecs_cluster.this.name
            }
            dimensions {
              name  = "ServiceName"
              value = aws_ecs_service.worker[0].name
            }
          }
        }
      }
      metrics {
        id          = "e1"
        label       = "Embedding backlog per running worker task"
        expression  = "m1 / m2"
        return_data = true
      }
    }
  }
}

# ---- Outputs -------------------------------------------------------------------------------------

output "ecr_repository_url" {
  value = aws_ecr_repository.this.repository_url
}

output "ecr_repository_arn" {
  value = aws_ecr_repository.this.arn
}

output "ecs_cluster_name" {
  value = aws_ecs_cluster.this.name
}

output "ecs_cluster_arn" {
  value = aws_ecs_cluster.this.arn
}

output "ecs_service_names" {
  value = {
    api    = try(aws_ecs_service.api[0].name, null)
    worker = try(aws_ecs_service.worker[0].name, null)
  }
}

output "task_definition_arns" {
  value = { for k, t in aws_ecs_task_definition.this : k => t.arn }
}

output "alb_dns_name" {
  value = try(aws_lb.api[0].dns_name, null)
}

output "alb_arn_suffix" {
  value = try(aws_lb.api[0].arn_suffix, null)
}

output "target_group_arn_suffix" {
  value = try(aws_lb_target_group.api[0].arn_suffix, null)
}

output "log_group_arns" {
  value = { for k, g in aws_cloudwatch_log_group.ecs : k => g.arn }
}

# Phase 15 plan 8: read back from the resources (envs/dev/tests/aws_mode_infra.tftest.hcl).
output "container_insights" {
  value = one([for s in aws_ecs_cluster.this.setting : s.value if s.name == "containerInsights"])
}

locals {
  worker_backlog_metrics = try(one(one(aws_appautoscaling_policy.worker_backlog[0].target_tracking_scaling_policy_configuration).customized_metric_specification).metrics, [])
}

output "worker_autoscaling" {
  value = {
    targets         = length(aws_appautoscaling_target.worker)
    min_capacity    = try(aws_appautoscaling_target.worker[0].min_capacity, null)
    max_capacity    = try(aws_appautoscaling_target.worker[0].max_capacity, null)
    policy_type     = try(aws_appautoscaling_policy.worker_backlog[0].policy_type, null)
    target_value    = try(one(aws_appautoscaling_policy.worker_backlog[0].target_tracking_scaling_policy_configuration).target_value, null)
    expression      = one([for m in local.worker_backlog_metrics : m.expression if m.id == "e1"])
    queue_dimension = one([for m in local.worker_backlog_metrics : one(one(one(m.metric_stat).metric).dimensions).value if m.id == "m1"])
    task_dimensions = one([for m in local.worker_backlog_metrics : sort([for d in one(one(m.metric_stat).metric).dimensions : d.name]) if m.id == "m2"])
  }
}

# Environment of each family as registered (keys only, values are names and IDs).
output "family_environment_keys" {
  value = { for f, l in local.family_environment : f => [for e in l : e.name] }
}

output "release_loader_task_definition_count" {
  value = length([for k, _ in aws_ecs_task_definition.this : k if k == "release_loader"])
}
