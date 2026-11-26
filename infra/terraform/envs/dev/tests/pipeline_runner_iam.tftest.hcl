# Pipeline-runner role: read access for `aws emr describe-cluster` (Phase 15 repair: run A attempts 2
# and 3 got AccessDenied on elasticmapreduce:ListInstanceGroups, so the script printed state=UNKNOWN).
# Plan against a mocked AWS provider: no credentials, no AWS call, no backend. The policy JSON is
# mocked, so the assertions read the statement back from the policy document's configured blocks.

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

run "describe_cluster_reads_are_granted_and_scoped" {
  command = plan

  assert {
    condition     = length(module.iam.pipeline_runner_inspect_clusters_statement) == 1
    error_message = "Exactly one InspectOwnClusters statement in the runner policy document."
  }
  assert {
    condition     = join(",", module.iam.pipeline_runner_inspect_clusters_statement[0].actions) == "elasticmapreduce:DescribeCluster,elasticmapreduce:ListBootstrapActions,elasticmapreduce:ListInstanceGroups,elasticmapreduce:ListSteps"
    error_message = "describe-cluster needs DescribeCluster, ListInstanceGroups, ListBootstrapActions; list-steps needs ListSteps; nothing else."
  }
  assert {
    condition     = join(",", module.iam.pipeline_runner_inspect_clusters_statement[0].resources) == "arn:aws:elasticmapreduce:us-east-1:000000000000:cluster/*"
    error_message = "Only this account's and Region's EMR clusters."
  }
  assert {
    condition = (length(module.iam.pipeline_runner_inspect_clusters_statement[0].conditions) == 1 &&
      module.iam.pipeline_runner_inspect_clusters_statement[0].conditions[0].variable == "elasticmapreduce:ResourceTag/scholarchain:environment" &&
    join(",", module.iam.pipeline_runner_inspect_clusters_statement[0].conditions[0].values) == "dev")
    error_message = "Only clusters tagged scholarchain:environment = dev."
  }
}
