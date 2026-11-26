# AmazonEMRServicePolicy_v2 tag requirements (Phase 15 repair: run A attempt 3 failed with "Service role
# scholarchain-dev-emr-service has insufficient EC2 permissions"; CloudTrail showed ec2:RunInstances on
# instance/* denied because the cluster request carried no for-use-with-amazon-emr-managed-policies tag).
# command = apply runs against the mocked provider only (no AWS): the state machine definition embeds
# subnet and security group IDs, which are known only after a (mocked) apply.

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

run "create_cluster_sends_the_emr_managed_policy_tag" {
  command = apply

  assert {
    condition = contains(
      [for t in jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters.Tags : "${t.Key}=${t.Value}"],
      "for-use-with-amazon-emr-managed-policies=true"
    )
    error_message = "CreateCluster must tag the cluster for-use-with-amazon-emr-managed-policies=true (EMR propagates it to instances, volumes, ENIs)."
  }
  assert {
    condition = contains(
      [for t in jsondecode(module.workflow.state_machine_definition).States.CreateCluster.Parameters.Tags : "${t.Key}=${t.Value}"],
      "scholarchain:environment=dev"
    )
    error_message = "CreateCluster must keep the environment tag (RunJobFlow, AddTags, and runner conditions depend on it)."
  }
}

# Phase 15 repair 5 (attempt 4 BOOTSTRAP_FAILURE: the EMR node groups had no outbound rule). Mocked apply,
# so the security group IDs are known and each rule is checked against its own group.
run "emr_node_groups_have_all_traffic_egress" {
  command = apply

  assert {
    condition     = join(",", sort(keys(module.network.emr_node_egress))) == "emr_core,emr_primary"
    error_message = "Both EMR node groups (primary and core) must have the egress rule."
  }
  assert {
    condition     = alltrue([for k, r in module.network.emr_node_egress : r.ip_protocol == "-1" && r.cidr_ipv4 == "0.0.0.0/0"])
    error_message = "Each EMR node group egress rule must be all traffic to 0.0.0.0/0 (EMR private-subnet default)."
  }
  assert {
    condition     = alltrue([for k, r in module.network.emr_node_egress : r.on_group])
    error_message = "Each egress rule must be attached to its own EMR node security group."
  }
}

run "vpc_subnets_and_security_groups_carry_the_tag" {
  command = plan

  assert {
    condition     = module.network.emr_managed_policy_tags.vpc == "true"
    error_message = "The VPC must carry for-use-with-amazon-emr-managed-policies=true (EMR v2 requirement)."
  }
  assert {
    condition     = join(",", module.network.emr_managed_policy_tags.data_subnets) == "true,true"
    error_message = "Both data subnets must carry the EMR managed-policy tag."
  }
  assert {
    condition     = join(",", module.network.emr_managed_policy_tags.security_groups) == "true,true,true"
    error_message = "The three EMR security groups must carry the EMR managed-policy tag."
  }
}
