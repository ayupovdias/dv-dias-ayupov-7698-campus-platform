data "aws_caller_identity" "current" {}

data "aws_availability_zones" "available" {
  state            = "available"
  exclude_zone_ids = var.excluded_zone_ids

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  name         = var.prefix
  cluster_name = "${var.prefix}-eks"
  azs          = slice(data.aws_availability_zones.available.names, 0, 2)
  account_id   = data.aws_caller_identity.current.account_id
  registry     = "${local.account_id}.dkr.ecr.${var.region}.amazonaws.com"
  environments = ["prod", "staging"]

  namespaces = {
    prod             = "${var.prefix}-prod"
    staging          = "${var.prefix}-staging"
    monitoring       = "${var.prefix}-monitoring"
    logging          = "${var.prefix}-logging"
    external_secrets = "${var.prefix}-external-secrets"
  }

  tags = {
    Project   = var.prefix
    Owner     = "Dias Aiupov S23069825"
    Course    = "CSS4003"
    Theme     = "Art exhibitions"
    ManagedBy = "terraform"
  }
}
