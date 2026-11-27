# Spark Scala 2.13 bootstrap (Phase 15 plan 8): the CreateClusterSparkScala213 path, its
# BootstrapActions, and the ValidateInput refusal when the bootstrap is not configured.
# Mocked AWS provider only: no credentials, no AWS call, no backend. Mocked-apply runs (in-memory test
# state, discarded at the end): the definition embeds subnet and security group IDs known only after
# a (mocked) apply. Run from infra/terraform/envs/dev: terraform init -backend=false, then terraform test.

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
      arn = "arn:aws:s3:::mock-bucket"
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
}

variables {
  budget_notification_emails = ["budget-alerts@example.invalid"]
}

run "default_disabled_refuses_bootstrap_input" {
  command = apply

  assert {
    condition     = !contains(keys(jsondecode(module.workflow.state_machine_definition).States), "CreateClusterSparkScala213")
    error_message = "With spark_scala213_dist_sha512 empty there must be no CreateClusterSparkScala213 state."
  }
  assert {
    condition     = jsondecode(module.workflow.state_machine_definition).States.ValidateInput.Choices[2].Next == "SparkBootstrapNotConfigured"
    error_message = "With the bootstrap disabled, sparkScala213Bootstrap = true must be refused before any cluster exists."
  }
  assert {
    condition     = jsondecode(module.workflow.state_machine_definition).States.SparkBootstrapNotConfigured.Type == "Fail"
    error_message = "SparkBootstrapNotConfigured must be a Fail state."
  }
  assert {
    condition     = jsondecode(module.workflow.state_machine_definition).States.ValidateInput.Default == "CreateCluster"
    error_message = "Inputs without sparkScala213Bootstrap must still go to the plain CreateCluster (no change for the Hadoop stage)."
  }
  assert {
    condition     = !contains(keys(jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters), "BootstrapActions")
    error_message = "The plain CreateCluster must send no BootstrapActions."
  }
  assert {
    condition     = module.workflow.spark_scala213 == null
    error_message = "The spark_scala213 output must be null when disabled (no bootstrap object)."
  }
}

run "enabled_bootstrap_path" {
  command = apply

  variables {
    spark_scala213_dist_sha512 = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  }

  assert {
    condition     = jsondecode(module.workflow.state_machine_definition).States.ValidateInput.Choices[2].Next == "CreateClusterSparkScala213"
    error_message = "sparkScala213Bootstrap = true must route to CreateClusterSparkScala213."
  }
  assert {
    condition = jsondecode(module.workflow.state_machine_definition).States.ValidateInput.Choices[2].And == [
      { Variable = "$.sparkScala213Bootstrap", IsPresent = true },
      { Variable = "$.sparkScala213Bootstrap", BooleanEquals = true },
    ]
    error_message = "The bootstrap route must require sparkScala213Bootstrap present and true."
  }
  assert {
    condition     = jsondecode(module.workflow.state_machine_definition).States.CreateClusterSparkScala213.Parameters.BootstrapActions[0].ScriptBootstrapAction.Path == "s3://scholarchain-dev-artifacts-000000000000/artifacts/spark-dist/bootstrap-spark-scala213.sh"
    error_message = "The bootstrap script must be the Terraform-managed object under artifacts/spark-dist/."
  }
  assert {
    condition = jsondecode(module.workflow.state_machine_definition).States.CreateClusterSparkScala213.Parameters.BootstrapActions[0].ScriptBootstrapAction.Args == [
      "s3://scholarchain-dev-artifacts-000000000000/artifacts/spark-dist/spark-3.5.8-bin-hadoop3-scala2.13.tgz",
      "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
      "us-east-1",
    ]
    error_message = "Bootstrap arguments must be exactly the tarball URI, the pinned SHA-512, and the Region."
  }
  assert {
    condition     = length(jsondecode(module.workflow.state_machine_definition).States.CreateClusterSparkScala213.Parameters.BootstrapActions) == 1
    error_message = "Exactly one bootstrap action."
  }
  assert {
    condition = (jsondecode(module.workflow.state_machine_definition).States.CreateClusterSparkScala213.Parameters.Instances ==
    jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters.Instances)
    error_message = "The bootstrap cluster must have the same instances, subnet, and security groups as the plain cluster."
  }
  assert {
    condition = (jsondecode(module.workflow.state_machine_definition).States.CreateClusterSparkScala213.Parameters.Tags ==
    jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters.Tags)
    error_message = "The bootstrap cluster must carry the same tags (Step Functions role RequestTag condition, EMR v2 policy tag)."
  }
  assert {
    condition     = !contains(keys(jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters), "BootstrapActions")
    error_message = "The plain CreateCluster (Hadoop stage) must still send no BootstrapActions."
  }
  assert {
    condition = (jsondecode(module.workflow.state_machine_definition).States.CreateClusterSparkScala213.Catch[0].Next == "FindStartingCluster" &&
    jsondecode(module.workflow.state_machine_definition).States.CreateClusterSparkScala213.Next == "RunSteps")
    error_message = "The bootstrap cluster must share the failure cleanup path and the step runner."
  }
  assert {
    condition     = !contains(keys(jsondecode(module.workflow.state_machine_definition).States), "SparkBootstrapNotConfigured")
    error_message = "When enabled there is no refusal state."
  }
  assert {
    condition     = module.workflow.spark_scala213.bootstrap_objects == 1
    error_message = "Terraform must upload exactly one bootstrap script object."
  }
}

run "sha512_with_file_name_rejected" {
  command = plan

  variables {
    spark_scala213_dist_sha512 = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef  spark.tgz"
  }

  expect_failures = [var.spark_scala213_dist_sha512]
}

run "uppercase_sha512_rejected" {
  command = plan

  variables {
    spark_scala213_dist_sha512 = "0123456789ABCDEF0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  }

  expect_failures = [var.spark_scala213_dist_sha512]
}

run "dist_key_outside_spark_dist_rejected" {
  command = plan

  variables {
    spark_scala213_dist_key = "artifacts/other/spark.tgz"
  }

  expect_failures = [var.spark_scala213_dist_key]
}
