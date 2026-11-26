output "vpc_id" {
  value = aws_vpc.this.id
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "app_subnet_ids" {
  value = aws_subnet.app[*].id
}

output "data_subnet_ids" {
  value = aws_subnet.data[*].id
}

# Phase 15 D2 (enable_nat_gateway). Counts and CIDRs are known at plan time; used by
# envs/dev/tests/network_nat.tftest.hcl.
output "data_egress" {
  value = {
    nat_gateway_count       = length(aws_nat_gateway.data_egress)
    eip_count               = length(aws_eip.nat)
    data_route_table_count  = length(aws_route_table.data)
    data_default_route_cidr = [for r in aws_route.data_nat_egress : r.destination_cidr_block]
    gateway_endpoint_tables = length(local.gateway_endpoint_route_table_ids)
  }
}

# Route-table wiring (repair F3b). IDs are known only after apply (tests use a mocked apply).
output "route_wiring" {
  value = {
    private_route_table_id   = aws_route_table.private.id
    data_route_table_ids     = aws_route_table.data[*].id
    app_association_tables   = aws_route_table_association.app[*].route_table_id
    data_association_tables  = aws_route_table_association.data[*].route_table_id
    s3_endpoint_tables       = sort(tolist(aws_vpc_endpoint.s3.route_table_ids))
    dynamodb_endpoint_tables = sort(tolist(aws_vpc_endpoint.dynamodb.route_table_ids))
  }
}

# Phase 15 repair: EMR managed-policy tag on the VPC, data subnets, and EMR security groups (the v2
# service policy acts only on resources carrying it). Used by envs/dev/tests/emr_v2_tags.tftest.hcl.
output "emr_managed_policy_tags" {
  value = {
    vpc             = lookup(aws_vpc.this.tags, "for-use-with-amazon-emr-managed-policies", null)
    data_subnets    = [for s in aws_subnet.data : lookup(s.tags, "for-use-with-amazon-emr-managed-policies", null)]
    security_groups = [for g in [aws_security_group.emr_primary, aws_security_group.emr_core, aws_security_group.emr_service_access] : lookup(g.tags, "for-use-with-amazon-emr-managed-policies", null)]
  }
}

# Phase 15 repair 5: egress of the EMR node groups, read from the rule resources themselves. Used by
# envs/dev/tests/emr_v2_tags.tftest.hcl (fails if a rule is deleted or narrowed).
output "emr_node_egress" {
  value = {
    for k, r in aws_vpc_security_group_egress_rule.emr_nodes_all : k => {
      ip_protocol = r.ip_protocol
      cidr_ipv4   = r.cidr_ipv4
      on_group    = r.security_group_id == (k == "emr_primary" ? aws_security_group.emr_primary.id : aws_security_group.emr_core.id)
    }
  }
}

output "s3_gateway_endpoint_id" {
  value = aws_vpc_endpoint.s3.id
}

output "dynamodb_gateway_endpoint_id" {
  value = aws_vpc_endpoint.dynamodb.id
}

output "interface_endpoint_ids" {
  value = { for k, e in aws_vpc_endpoint.interface : k => e.id }
}

output "security_group_ids" {
  value = {
    alb                = aws_security_group.alb.id
    api                = aws_security_group.api.id
    worker             = aws_security_group.worker.id
    neptune            = aws_security_group.neptune.id
    endpoints          = aws_security_group.endpoints.id
    emr_primary        = aws_security_group.emr_primary.id
    emr_core           = aws_security_group.emr_core.id
    emr_service_access = aws_security_group.emr_service_access.id
  }
}
