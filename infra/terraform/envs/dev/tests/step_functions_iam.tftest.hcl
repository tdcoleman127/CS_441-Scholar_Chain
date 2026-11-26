# Step Functions role: CreateCluster dependent actions (Phase 15 repair after run A failed with
# "not authorized to perform: elasticmapreduce:AddTags on resource: ...:cluster/*").
# Plan against a mocked AWS provider: no credentials, no AWS call, no backend.
# The policy document's rendered JSON is mocked, so the first run reads the statement blocks back
# from the data source's configuration (what the real provider renders); the second run checks the
# module's source list.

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
}

variables {
  budget_notification_emails = ["budget-alerts@example.invalid"]
}

# Repair F2a: the statements must reach the policy document itself (read back from the data source's
# statement blocks); deleting or changing the dynamic "statement" block fails this run.
run "create_cluster_dependencies_reach_the_policy_document" {
  command = plan

  assert {
    condition     = join(",", [for s in module.iam.step_functions_policy_create_statements : s.sid]) == "TagOwnClustersOnCreate,AttachAutoTerminationOnCreate,AttachManagedScalingOnCreate"
    error_message = "The policy document must contain exactly the three CreateCluster dependency statements."
  }
  assert {
    condition     = join(",", flatten([for s in module.iam.step_functions_policy_create_statements : s.actions])) == "elasticmapreduce:AddTags,elasticmapreduce:PutAutoTerminationPolicy,elasticmapreduce:PutManagedScalingPolicy"
    error_message = "The policy document statements must grant only AddTags, PutAutoTerminationPolicy, PutManagedScalingPolicy."
  }
  assert {
    condition     = alltrue([for s in module.iam.step_functions_policy_create_statements : join(",", s.resources) == "arn:aws:elasticmapreduce:us-east-1:000000000000:cluster/*"])
    error_message = "Each policy document statement must be limited to this account's and Region's EMR clusters."
  }
  assert {
    condition = alltrue([for s in module.iam.step_functions_policy_create_statements :
      length(s.conditions) == 1 && s.conditions[0].test == "StringEquals" &&
    s.conditions[0].variable == "elasticmapreduce:ResourceTag/scholarchain:environment" && join(",", s.conditions[0].values) == "dev"])
    error_message = "Each policy document statement must require the cluster tag scholarchain:environment = dev."
  }
}

run "create_cluster_dependencies_are_scoped" {
  command = plan

  assert {
    condition     = [for s in module.iam.step_functions_emr_create_statements : s.sid] == ["TagOwnClustersOnCreate", "AttachAutoTerminationOnCreate", "AttachManagedScalingOnCreate"]
    error_message = "Exactly the three reviewed CreateCluster dependency statements, in order."
  }
  assert {
    condition     = join(",", flatten([for s in module.iam.step_functions_emr_create_statements : s.actions])) == "elasticmapreduce:AddTags,elasticmapreduce:PutAutoTerminationPolicy,elasticmapreduce:PutManagedScalingPolicy"
    error_message = "Only AddTags, PutAutoTerminationPolicy, and PutManagedScalingPolicy; no other action."
  }
  assert {
    condition     = alltrue([for s in module.iam.step_functions_emr_create_statements : s.resources == ["arn:aws:elasticmapreduce:us-east-1:000000000000:cluster/*"]])
    error_message = "Every statement must be limited to this account's and Region's EMR clusters (no *)."
  }
  assert {
    condition = alltrue([for s in module.iam.step_functions_emr_create_statements :
    s.condition.test == "StringEquals" && s.condition.variable == "elasticmapreduce:ResourceTag/scholarchain:environment" && s.condition.values == ["dev"]])
    error_message = "Every statement must require the cluster tag scholarchain:environment = dev."
  }
}
