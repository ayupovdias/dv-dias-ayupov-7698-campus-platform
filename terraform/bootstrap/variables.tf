variable "region" {
  description = "AWS region for the Terraform state bucket."
  type        = string
  default     = "us-east-1"
}

variable "prefix" {
  description = "Resource name prefix from the personal variant."
  type        = string
  default     = "dv-dias-ayupov-7698"
}
