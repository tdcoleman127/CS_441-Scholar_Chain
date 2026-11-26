# enable_nat_gateway (Phase 15 D2): off by default; when on, exactly one NAT gateway, one EIP, one
# data-only route table with one default route, and both gateway endpoints on both private tables.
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
  # Mocked apply (repair F3b): computed ARNs that other resources validate must look like ARNs.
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

run "default_has_no_nat" {
  command = plan

  assert {
    condition     = var.enable_nat_gateway == false
    error_message = "enable_nat_gateway must default to false."
  }
  assert {
    condition     = module.network.data_egress.nat_gateway_count == 0 && module.network.data_egress.eip_count == 0
    error_message = "The default must create no NAT gateway and no Elastic IP."
  }
  assert {
    condition     = module.network.data_egress.data_route_table_count == 0 && length(module.network.data_egress.data_default_route_cidr) == 0
    error_message = "The default must create no data route table and no default route."
  }
  assert {
    condition     = module.network.data_egress.gateway_endpoint_tables == 1
    error_message = "By default the gateway endpoints stay on the single private route table (no change)."
  }
}

run "nat_on_adds_egress_for_data_only" {
  command = plan

  variables {
    enable_nat_gateway = true
  }

  assert {
    condition     = module.network.data_egress.nat_gateway_count == 1 && module.network.data_egress.eip_count == 1
    error_message = "enable_nat_gateway = true must create exactly one NAT gateway and one Elastic IP."
  }
  assert {
    condition     = module.network.data_egress.data_route_table_count == 1
    error_message = "enable_nat_gateway = true must create exactly one data route table."
  }
  assert {
    condition     = module.network.data_egress.data_default_route_cidr == ["0.0.0.0/0"]
    error_message = "The data route table must hold exactly one IPv4 default route."
  }
  assert {
    condition     = module.network.data_egress.gateway_endpoint_tables == 2
    error_message = "S3 and DynamoDB gateway endpoints must attach to both private route tables."
  }
}

# Repair F3b: route-table wiring by ID. command = apply runs against the mocked provider only (no AWS);
# route table IDs exist only after a (mocked) apply.

run "wiring_default_all_private" {
  command = apply

  assert {
    condition     = alltrue([for t in module.network.route_wiring.app_association_tables : t == module.network.route_wiring.private_route_table_id])
    error_message = "App subnets must stay on the private route table."
  }
  assert {
    condition     = alltrue([for t in module.network.route_wiring.data_association_tables : t == module.network.route_wiring.private_route_table_id])
    error_message = "With NAT off, data subnets must stay on the private route table (no change)."
  }
  assert {
    condition     = length(module.network.route_wiring.data_route_table_ids) == 0
    error_message = "With NAT off there is no data route table."
  }
  assert {
    condition = (module.network.route_wiring.s3_endpoint_tables == tolist([module.network.route_wiring.private_route_table_id]) &&
    module.network.route_wiring.dynamodb_endpoint_tables == tolist([module.network.route_wiring.private_route_table_id]))
    error_message = "With NAT off, both gateway endpoints attach to the private route table only."
  }
}

run "wiring_nat_moves_data_only" {
  command = apply

  variables {
    enable_nat_gateway = true
  }

  assert {
    condition     = alltrue([for t in module.network.route_wiring.app_association_tables : t == module.network.route_wiring.private_route_table_id])
    error_message = "With NAT on, app subnets must stay on the private route table (no default route)."
  }
  assert {
    condition     = length(module.network.route_wiring.data_association_tables) == 2 && alltrue([for t in module.network.route_wiring.data_association_tables : t == module.network.route_wiring.data_route_table_ids[0]])
    error_message = "With NAT on, both data subnets must move to the data route table."
  }
  assert {
    condition     = module.network.route_wiring.data_route_table_ids[0] != module.network.route_wiring.private_route_table_id
    error_message = "The data route table must be separate from the private route table."
  }
  assert {
    condition = (module.network.route_wiring.s3_endpoint_tables == sort([module.network.route_wiring.private_route_table_id, module.network.route_wiring.data_route_table_ids[0]]) &&
    module.network.route_wiring.dynamodb_endpoint_tables == sort([module.network.route_wiring.private_route_table_id, module.network.route_wiring.data_route_table_ids[0]]))
    error_message = "With NAT on, both gateway endpoints attach to exactly the private and data route tables."
  }
}
