module "ebs_csi_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.12"

  name                      = "${local.name}-ebs-csi"
  use_name_prefix           = false
  attach_aws_ebs_csi_policy = true
  aws_ebs_csi_policy_name   = "${local.name}-ebs-csi"
}

module "lbc_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.12"

  name                            = "${local.name}-lbc"
  use_name_prefix                 = false
  attach_aws_lb_controller_policy = true
  aws_lb_controller_policy_name   = "${local.name}-lbc"

  associations = {
    controller = {
      cluster_name    = module.eks.cluster_name
      namespace       = "kube-system"
      service_account = "${local.name}-lbc"
    }
  }
}

module "external_secrets_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.12"

  name                                  = "${local.name}-external-secrets"
  use_name_prefix                       = false
  attach_external_secrets_policy        = true
  external_secrets_policy_name          = "${local.name}-external-secrets"
  external_secrets_secrets_manager_arns = [for secret in aws_secretsmanager_secret.this : secret.arn]

  associations = {
    controller = {
      cluster_name    = module.eks.cluster_name
      namespace       = local.namespaces.external_secrets
      service_account = "${local.name}-external-secrets"
    }
  }
}

module "fluent_bit_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.12"

  name                 = "${local.name}-fluent-bit"
  use_name_prefix      = false
  attach_custom_policy = true

  policy_statements = [
    {
      sid       = "WriteContainerLogs"
      actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
      resources = [aws_cloudwatch_log_group.containers.arn, "${aws_cloudwatch_log_group.containers.arn}:*"]
    }
  ]

  associations = {
    daemonset = {
      cluster_name    = module.eks.cluster_name
      namespace       = local.namespaces.logging
      service_account = "${local.name}-fluent-bit"
    }
  }
}

module "backup_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.12"

  name                 = "${local.name}-backup"
  use_name_prefix      = false
  attach_custom_policy = true

  policy_statements = [
    {
      sid       = "ListBackups"
      actions   = ["s3:ListBucket"]
      resources = [aws_s3_bucket.backups.arn]
    },
    {
      sid       = "ReadWriteBackups"
      actions   = ["s3:GetObject", "s3:PutObject"]
      resources = ["${aws_s3_bucket.backups.arn}/*"]
    }
  ]

  associations = {
    prod = {
      cluster_name    = module.eks.cluster_name
      namespace       = local.namespaces.prod
      service_account = "${local.name}-backup"
    }
  }
}

module "app_pod_identity" {
  source   = "terraform-aws-modules/eks-pod-identity/aws"
  version  = "~> 2.12"
  for_each = toset(local.environments)

  name                 = "${local.name}-app-${each.key}"
  use_name_prefix      = false
  attach_custom_policy = true

  policy_statements = [
    {
      sid       = "ListAttachments"
      actions   = ["s3:ListBucket"]
      resources = [aws_s3_bucket.attachments[each.key].arn]
    },
    {
      sid       = "ReadWriteAttachments"
      actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
      resources = ["${aws_s3_bucket.attachments[each.key].arn}/*"]
    }
  ]

  associations = {
    app = {
      cluster_name    = module.eks.cluster_name
      namespace       = local.namespaces[each.key]
      service_account = "${local.name}-app"
    }
  }
}
