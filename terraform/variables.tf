variable "region" {
  description = "AWS region. The variant uses N. Virginia."
  type        = string
  default     = "us-east-1"
}

variable "prefix" {
  description = "Resource name prefix from the personal variant. Every cloud and Kubernetes name starts with it."
  type        = string
  default     = "dv-dias-ayupov-7698"
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC from the personal variant."
  type        = string
  default     = "10.37.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "Public subnets, one per availability zone. Only the load balancer and the NAT gateway live here."
  type        = list(string)
  default     = ["10.37.0.0/24", "10.37.1.0/24"]
}

variable "private_subnet_cidrs" {
  description = "Private subnets, one per availability zone. Kubernetes nodes, pods and the database live here."
  type        = list(string)
  default     = ["10.37.16.0/20", "10.37.32.0/20"]
}

variable "excluded_zone_ids" {
  description = "Availability zone IDs that EKS does not support in us-east-1."
  type        = list(string)
  default     = ["use1-az3"]
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version. 1.36 is in standard support until August 2027."
  type        = string
  default     = "1.36"
}

variable "node_instance_type" {
  description = "EC2 instance type of the EKS worker nodes."
  type        = string
  default     = "t3.large"
}

variable "node_min_size" {
  description = "Minimum number of worker nodes."
  type        = number
  default     = 2
}

variable "node_desired_size" {
  description = "Desired number of worker nodes. The variant needs at least two nodes."
  type        = number
  default     = 2
}

variable "node_max_size" {
  description = "Maximum number of worker nodes."
  type        = number
  default     = 3
}

variable "node_disk_size_gb" {
  description = "Root disk size of every worker node in GB."
  type        = number
  default     = 40
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "Networks that may reach the public EKS API endpoint. Access still needs IAM authentication."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "github_repository" {
  description = "GitHub repository (owner/name) that may assume the CI/CD role through OIDC."
  type        = string
  default     = "ayupovdias/dv-dias-ayupov-7698-campus-platform"
}

variable "create_github_oidc_provider" {
  description = "Create the GitHub OIDC provider. Set to false if the account already has one."
  type        = bool
  default     = true
}

variable "log_retention_days" {
  description = "Retention of the container logs in CloudWatch Logs."
  type        = number
  default     = 14
}

variable "backup_retention_days" {
  description = "Days to keep database backups in S3 (personal variant)."
  type        = number
  default     = 7
}

variable "budget_limit_usd" {
  description = "Monthly cost budget in USD."
  type        = number
  default     = 150
}

variable "budget_email" {
  description = "Email for budget alerts. Leave empty to skip the budget."
  type        = string
  default     = ""
}
