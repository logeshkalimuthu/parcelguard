variable "operator_cidr" {
  type        = string
  description = "Operator IPv4 address with /32 prefix for the Kubernetes API"
  validation {
    condition     = can(cidrnetmask(var.operator_cidr)) && endswith(var.operator_cidr, "/32")
    error_message = "A single trusted IPv4 /32 is required."
  }
}
variable "budget_email" {
  type      = string
  sensitive = true
  validation {
    condition     = can(regex("^[^@ ]+@[^@ ]+\\.[^@ ]+$", var.budget_email))
    error_message = "An email address is required for budget notifications."
  }
}
locals {
  name  = "parcelguard"
  zones = ["us-east-1a", "us-east-1b"]
}
resource "aws_budgets_budget" "lab" {
  name         = "parcelguard-account-guardrail"
  budget_type  = "COST"
  limit_amount = "5"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 50
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.budget_email]
  }
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 90
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.budget_email]
  }
}
resource "aws_vpc" "lab" {
  depends_on           = [aws_budgets_budget.lab]
  cidr_block           = "10.62.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags                 = { Name = local.name }
}
resource "aws_internet_gateway" "egress" {
  vpc_id = aws_vpc.lab.id
}
resource "aws_subnet" "workers" {
  count             = 2
  vpc_id            = aws_vpc.lab.id
  cidr_block        = cidrsubnet(aws_vpc.lab.cidr_block, 4, count.index)
  availability_zone = local.zones[count.index]
  # Lab uses direct egress to avoid NAT gateway charges. No inbound SSH.
  map_public_ip_on_launch = true
  tags                    = { Name = "parcelguard-${count.index}" }
}
resource "aws_route_table" "lab" {
  vpc_id = aws_vpc.lab.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.egress.id
  }
}
resource "aws_route_table_association" "worker" {
  count          = 2
  subnet_id      = aws_subnet.workers[count.index].id
  route_table_id = aws_route_table.lab.id
}
resource "aws_security_group" "control" {
  name_prefix = "parcelguard-control-"
  description = "Additional API group with no external ingress. EKS manages cluster-internal access."
  vpc_id      = aws_vpc.lab.id
}
resource "aws_cloudwatch_log_group" "control" {
  depends_on        = [aws_budgets_budget.lab]
  name              = "/aws/eks/parcelguard/cluster"
  retention_in_days = 7
}
resource "aws_eks_cluster" "lab" {
  name                      = local.name
  version                   = "1.35"
  role_arn                  = aws_iam_role.service["cluster"].arn
  enabled_cluster_log_types = ["api", "audit", "authenticator"]
  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = true
  }
  upgrade_policy {
    support_type = "STANDARD"
  }
  vpc_config {
    subnet_ids              = aws_subnet.workers[*].id
    security_group_ids      = [aws_security_group.control.id]
    endpoint_private_access = true
    endpoint_public_access  = true
    public_access_cidrs     = [var.operator_cidr]
  }
  depends_on = [aws_iam_role_policy_attachment.services, aws_cloudwatch_log_group.control, aws_route_table_association.worker]
}
resource "aws_launch_template" "worker" {
  name_prefix = "parcelguard-"
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    http_endpoint               = "enabled"
  }
  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      encrypted             = true
      volume_size           = 24
      volume_type           = "gp3"
      delete_on_termination = true
    }
  }
}
resource "aws_eks_node_group" "lab" {
  cluster_name    = aws_eks_cluster.lab.name
  node_group_name = "shipping"
  node_role_arn   = aws_iam_role.service["worker"].arn
  subnet_ids      = aws_subnet.workers[*].id
  ami_type        = "AL2023_x86_64_STANDARD"
  instance_types  = ["t3.large"]
  capacity_type   = "ON_DEMAND"
  launch_template {
    id      = aws_launch_template.worker.id
    version = tostring(aws_launch_template.worker.latest_version)
  }
  scaling_config {
    min_size     = 2
    desired_size = 2
    max_size     = 2
  }
  update_config { max_unavailable = 1 }
  depends_on = [aws_iam_role_policy_attachment.services]
}
resource "aws_eks_addon" "cni" {
  cluster_name                = aws_eks_cluster.lab.name
  addon_name                  = "vpc-cni"
  resolve_conflicts_on_create = "OVERWRITE"
  configuration_values        = jsonencode({ enableNetworkPolicy = "true" })
  depends_on                  = [aws_eks_node_group.lab]
}
resource "aws_ecr_repository" "api" {
  depends_on           = [aws_budgets_budget.lab]
  name                 = local.name
  image_tag_mutability = "IMMUTABLE"
  image_scanning_configuration { scan_on_push = true }
  encryption_configuration { encryption_type = "AES256" }
  force_delete = false
}
output "repository_url" { value = aws_ecr_repository.api.repository_url }
output "cluster" { value = aws_eks_cluster.lab.name }
output "release_policy" { value = aws_iam_policy.release.arn }
