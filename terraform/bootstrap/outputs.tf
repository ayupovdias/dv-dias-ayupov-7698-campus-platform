output "state_bucket" {
  description = "S3 bucket that keeps the remote Terraform state of the platform stack."
  value       = aws_s3_bucket.state.bucket
}
