output "role_arns" {
  description = "Role ARNs by purpose. deployment is null until deployer_principal_arns is set."
  value = {
    emr_service         = aws_iam_role.emr_service.arn
    emr_instance        = aws_iam_role.emr_instance.arn
    ecs_execution       = aws_iam_role.ecs_execution.arn
    api_task            = aws_iam_role.api_task.arn
    worker_task         = aws_iam_role.worker_task.arn
    runtime_reader      = aws_iam_role.runtime_reader.arn
    embedding_ingestion = aws_iam_role.embedding_ingestion.arn
    release_loader      = aws_iam_role.release_loader.arn
    neptune_loader      = aws_iam_role.neptune_loader.arn
    step_functions      = aws_iam_role.step_functions.arn
    deployment          = try(aws_iam_role.deployment[0].arn, null)
    pipeline_runner     = try(aws_iam_role.pipeline_runner[0].arn, null)
  }
}

output "pipeline_runner_role_arn" {
  description = "Role for scripts/run-bounded-pipeline.sh. null until pipeline_runner_principal_arns is set."
  value       = try(aws_iam_role.pipeline_runner[0].arn, null)
}

output "role_names" {
  description = "Role names, for part B policy attachments (Neptune data plane)."
  value = {
    api_task            = aws_iam_role.api_task.name
    worker_task         = aws_iam_role.worker_task.name
    runtime_reader      = aws_iam_role.runtime_reader.name
    embedding_ingestion = aws_iam_role.embedding_ingestion.name
    release_loader      = aws_iam_role.release_loader.name
  }
}

# Phase 15 plan 8: the new and changed statements as they reach the policy documents (read back from
# the data sources' statement blocks). Used by envs/dev/tests/aws_mode_infra.tftest.hcl.
output "aws_mode_statements" {
  value = {
    worker = {
      for s in data.aws_iam_policy_document.worker_task.statement : s.sid => {
        actions   = sort(tolist(s.actions))
        resources = sort(tolist(s.resources))
      } if contains(["ConsumeEmbeddingWork", "WriteVectors", "WriteSemanticContext", "RecordIngestion"], coalesce(s.sid, "-"))
    }
    release_loader = {
      for s in data.aws_iam_policy_document.release_loader.statement : s.sid => {
        actions   = sort(tolist(s.actions))
        resources = sort(tolist(s.resources))
      }
    }
  }
}

output "emr_instance_profile_arn" {
  value = aws_iam_instance_profile.emr_instance.arn
}

output "emr_instance_profile_name" {
  description = "RunJobFlow JobFlowRole (part B state machine)."
  value       = aws_iam_instance_profile.emr_instance.name
}

# The CreateCluster dependent-action statements fed into the step-functions policy document (Phase
# 15 repair). Used by envs/dev/tests/step_functions_iam.tftest.hcl.
output "step_functions_emr_create_statements" {
  value = local.step_functions_emr_create_statements
}

# The same statements as they reach the step-functions policy document: read back from the data
# source's statement blocks (its configured input), so the test fails if the dynamic block is removed
# or changed. Only the three CreateCluster dependency statements are selected.
output "step_functions_policy_create_statements" {
  value = [
    for s in data.aws_iam_policy_document.step_functions.statement : {
      sid        = s.sid
      actions    = sort(tolist(s.actions))
      resources  = sort(tolist(s.resources))
      conditions = [for c in s.condition : { test = c.test, variable = c.variable, values = tolist(c.values) }]
    } if contains(["TagOwnClustersOnCreate", "AttachAutoTerminationOnCreate", "AttachManagedScalingOnCreate"], coalesce(s.sid, "-"))
  ]
}

# Phase 15 repair: the EMR cleanup service-linked role (null when not created by this state). Used by
# envs/dev/tests/emr_service_linked_role.tftest.hcl.
# Review-07: counted from the resource itself, not from the toggle, so the test is not a tautology.
output "emr_cleanup_service_linked_role" {
  value = {
    count             = length(aws_iam_service_linked_role.emr_cleanup)
    aws_service_names = [for r in aws_iam_service_linked_role.emr_cleanup : r.aws_service_name]
  }
}

# Phase 15 repair: the runner's InspectOwnClusters statement as it reaches the policy document (read
# back from the data source's statement blocks). Used by envs/dev/tests/pipeline_runner_iam.tftest.hcl.
output "pipeline_runner_inspect_clusters_statement" {
  value = [
    for s in data.aws_iam_policy_document.pipeline_runner.statement : {
      actions    = sort(tolist(s.actions))
      resources  = sort(tolist(s.resources))
      conditions = [for c in s.condition : { test = c.test, variable = c.variable, values = tolist(c.values) }]
    } if coalesce(s.sid, "-") == "InspectOwnClusters"
  ]
}

output "emr_service_role_name" {
  description = "RunJobFlow ServiceRole (part B state machine)."
  value       = aws_iam_role.emr_service.name
}
