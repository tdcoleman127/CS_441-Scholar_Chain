# EMR managed scaling ComputeLimits (Phase 15 D1): the limits count core and task nodes only.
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
  # Mocked apply (repair F3a): computed ARNs that other resources validate must look like ARNs.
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

# Repair F3a: the assertions decode the state machine definition JSON (what CreateCluster sends to
# RunJobFlow), not a helper output. command = apply runs against the mocked provider only (no AWS):
# the definition embeds subnet and security group IDs, which are known only after a (mocked) apply.

run "fixed_size_sends_no_policy" {
  command = apply

  # Defaults: emr_core_instance_count = emr_core_max_instance_count = 2.
  assert {
    condition     = !contains(keys(jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters), "ManagedScalingPolicy")
    error_message = "Equal core size and ceiling must send no ManagedScalingPolicy in CreateCluster (fixed size)."
  }
  assert {
    condition     = module.workflow.managed_scaling_policy == null
    error_message = "The managed_scaling_policy output must be null for a fixed size."
  }
}

run "dev_ceiling_three_counts_core_only" {
  command = apply

  variables {
    emr_core_instance_count     = 2
    emr_core_max_instance_count = 3
  }

  assert {
    condition     = jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters.ManagedScalingPolicy.ComputeLimits.UnitType == "Instances"
    error_message = "CreateCluster must send UnitType = Instances."
  }
  assert {
    condition     = jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters.ManagedScalingPolicy.ComputeLimits.MinimumCapacityUnits == 2
    error_message = "CreateCluster MinimumCapacityUnits must equal emr_core_instance_count (no primary node)."
  }
  assert {
    condition     = jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters.ManagedScalingPolicy.ComputeLimits.MaximumCapacityUnits == 3
    error_message = "CreateCluster MaximumCapacityUnits must equal emr_core_max_instance_count (no primary node)."
  }
  assert {
    condition     = jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters.ManagedScalingPolicy.ComputeLimits.MaximumOnDemandCapacityUnits == 3
    error_message = "CreateCluster MaximumOnDemandCapacityUnits must equal emr_core_max_instance_count (no primary node)."
  }
  assert {
    condition     = jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters.ManagedScalingPolicy.ComputeLimits.MaximumCoreCapacityUnits == 3
    error_message = "CreateCluster MaximumCoreCapacityUnits must equal emr_core_max_instance_count."
  }
  assert {
    condition     = length(keys(jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters.ManagedScalingPolicy.ComputeLimits)) == 5
    error_message = "ComputeLimits must hold exactly the five reviewed keys."
  }
  assert {
    condition     = [for g in jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters.Instances.InstanceGroups : g.InstanceCount] == [1, 2]
    error_message = "CreateCluster must still start 1 primary and emr_core_instance_count (2) core nodes."
  }
}

run "ceiling_four_rejected_in_dev" {
  command = plan

  variables {
    emr_core_max_instance_count = 4
  }

  expect_failures = [var.emr_core_max_instance_count]
}

run "ceiling_below_core_size_rejected" {
  command = plan

  variables {
    emr_core_instance_count     = 3
    emr_core_max_instance_count = 2
  }

  expect_failures = [var.emr_core_max_instance_count]
}
