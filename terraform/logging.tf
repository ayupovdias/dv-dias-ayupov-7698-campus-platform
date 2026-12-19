resource "aws_cloudwatch_log_group" "containers" {
  name              = "/${local.name}/eks/containers"
  retention_in_days = var.log_retention_days
}
