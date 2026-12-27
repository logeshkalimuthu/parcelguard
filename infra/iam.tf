resource "aws_iam_role" "service" {
  for_each    = { cluster = "eks.amazonaws.com", worker = "ec2.amazonaws.com" }
  name_prefix = "parcelguard-${each.key}-"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = each.value } }]
  })
}
resource "aws_iam_role_policy_attachment" "services" {
  for_each = {
    AmazonEKSClusterPolicy             = "cluster"
    AmazonEKSWorkerNodePolicy          = "worker"
    AmazonEC2ContainerRegistryPullOnly = "worker"
    AmazonEKS_CNI_Policy               = "worker"
  }
  role       = aws_iam_role.service[each.value].name
  policy_arn = "arn:aws:iam::aws:policy/${each.key}"
}
# Attach separately to the existing trusted Linux release agent role.
resource "aws_iam_policy" "release" {
  name_prefix = "parcelguard-release-"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = "ecr:GetAuthorizationToken", Resource = "*" },
      {
        Effect   = "Allow"
        Action   = ["ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:DescribeImages", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
        Resource = aws_ecr_repository.api.arn
      }
    ]
  })
}
