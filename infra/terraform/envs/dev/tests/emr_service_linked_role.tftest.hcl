# EMR cleanup service-linked role (Phase 15 repair: run A attempt 2 failed EMR validation with
# "Service-linked role 'AWSServiceRoleForEMRCleanup' for EMR is required").
# Plan against a mocked AWS provider: no credentials, no AWS call, no backend.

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

run "dev_creates_the_emr_cleanup_role" {
  command = plan

  assert {
    condition     = var.create_emr_cleanup_service_linked_role == true
    error_message = "Dev must create the EMR cleanup service-linked role by default."
  }
  assert {
    condition     = module.iam.emr_cleanup_service_linked_role.count == 1
    error_message = "Exactly one EMR cleanup service-linked role (counted from the resource)."
  }
  assert {
    condition     = join(",", module.iam.emr_cleanup_service_linked_role.aws_service_names) == "elasticmapreduce.amazonaws.com"
    error_message = "The role must be linked to elasticmapreduce.amazonaws.com (AWSServiceRoleForEMRCleanup)."
  }
}

run "toggle_off_creates_nothing" {
  command = plan

  variables {
    create_emr_cleanup_service_linked_role = false
  }

  assert {
    condition     = module.iam.emr_cleanup_service_linked_role.count == 0
    error_message = "With the toggle off (role managed elsewhere), no service-linked role is planned."
  }
}
