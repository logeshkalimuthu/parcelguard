mock_provider "aws" {}
variables {
  operator_cidr = "192.0.2.10/32"
  budget_email  = "ops@example.org"
}
run "lab_boundaries" {
  command = plan
  assert {
    condition     = length(distinct(aws_subnet.workers[*].availability_zone)) == 2 && aws_eks_node_group.lab.scaling_config[0].max_size == 2
    error_message = "The lab must span two zones and cap node count."
  }
  assert {
    condition     = aws_eks_cluster.lab.vpc_config[0].endpoint_private_access && !contains(aws_eks_cluster.lab.vpc_config[0].public_access_cidrs, "0.0.0.0/0")
    error_message = "API access is too broad."
  }
  assert {
    condition     = aws_ecr_repository.api.image_tag_mutability == "IMMUTABLE" && aws_ecr_repository.api.image_scanning_configuration[0].scan_on_push && !aws_ecr_repository.api.force_delete
    error_message = "Registry protections disabled."
  }
  assert {
    condition     = aws_launch_template.worker.metadata_options[0].http_tokens == "required" && tonumber(aws_budgets_budget.lab.limit_amount) <= 5
    error_message = "IMDSv2 and the budget are required."
  }
}
run "reject_open_endpoint" {
  command = plan
  variables { operator_cidr = "0.0.0.0/0" }
  expect_failures = [var.operator_cidr]
}
