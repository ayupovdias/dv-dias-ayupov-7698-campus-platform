output "region" {
  description = "AWS region of the platform."
  value       = var.region
}

output "account_id" {
  description = "AWS account ID that runs the platform."
  value       = local.account_id
}

output "vpc_id" {
  description = "ID of the VPC."
  value       = module.vpc.vpc_id
}

output "vpc_cidr" {
  description = "CIDR block of the VPC (personal variant)."
  value       = module.vpc.vpc_cidr_block
}

output "public_subnets" {
  description = "CIDR blocks of the public subnets."
  value       = module.vpc.public_subnets_cidr_blocks
}

output "private_subnets" {
  description = "CIDR blocks of the private subnets."
  value       = module.vpc.private_subnets_cidr_blocks
}

output "nat_public_ip" {
  description = "Public IP of the NAT gateway used by nodes for outbound traffic."
  value       = module.vpc.nat_public_ips
}

output "cluster_name" {
  description = "Name of the EKS cluster."
  value       = module.eks.cluster_name
}

output "cluster_version" {
  description = "Kubernetes version of the EKS cluster."
  value       = module.eks.cluster_version
}

output "configure_kubectl" {
  description = "Command that writes the kubeconfig for this cluster."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "node_security_group_id" {
  description = "Security group of the worker nodes."
  value       = module.eks.node_security_group_id
}

output "ecr_registry" {
  description = "Amazon ECR registry host."
  value       = local.registry
}

output "ecr_repositories" {
  description = "ECR repository URLs for the app image and the ops image."
  value       = { for key, repository in aws_ecr_repository.this : key => repository.repository_url }
}

output "backup_bucket" {
  description = "S3 bucket with PostgreSQL backups. Objects expire after backup_retention_days."
  value       = aws_s3_bucket.backups.bucket
}

output "attachment_buckets" {
  description = "S3 buckets for exhibition attachments per environment."
  value       = { for env, bucket in aws_s3_bucket.attachments : env => bucket.bucket }
}

output "secret_names" {
  description = "Secrets Manager placeholders. Values are written by ops/seed-secrets.sh."
  value       = [for secret in aws_secretsmanager_secret.this : secret.name]
}

output "container_log_group" {
  description = "CloudWatch Logs group that receives all pod logs from Fluent Bit."
  value       = aws_cloudwatch_log_group.containers.name
}

output "github_actions_role_arn" {
  description = "IAM role for GitHub Actions. Save it as the AWS_ROLE_ARN repository variable."
  value       = aws_iam_role.github_actions.arn
}
