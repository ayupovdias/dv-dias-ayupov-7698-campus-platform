module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.30"

  name               = local.cluster_name
  kubernetes_version = var.kubernetes_version

  endpoint_public_access       = true
  endpoint_private_access      = true
  endpoint_public_access_cidrs = var.cluster_endpoint_public_access_cidrs

  enable_cluster_creator_admin_permissions = true

  enabled_log_types           = []
  create_cloudwatch_log_group = false

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  addons = {
    coredns    = {}
    kube-proxy = {}
    vpc-cni = {
      before_compute = true
      configuration_values = jsonencode({
        enableNetworkPolicy = "true"
      })
    }
    eks-pod-identity-agent = {
      before_compute = true
    }
    aws-ebs-csi-driver = {
      resolve_conflicts_on_create = "OVERWRITE"
      pod_identity_association = [
        {
          role_arn        = module.ebs_csi_pod_identity.iam_role_arn
          service_account = "ebs-csi-controller-sa"
        }
      ]
    }
  }

  access_entries = {
    github_actions = {
      principal_arn     = aws_iam_role.github_actions.arn
      kubernetes_groups = ["${local.name}-deployers"]
    }
  }

  eks_managed_node_groups = {
    general = {
      name                     = "${local.name}-ng"
      ami_type                 = "AL2023_x86_64_STANDARD"
      instance_types           = [var.node_instance_type]
      capacity_type            = "ON_DEMAND"
      min_size                 = var.node_min_size
      max_size                 = var.node_max_size
      desired_size             = var.node_desired_size
      subnet_ids               = [module.vpc.private_subnets[0]]
      iam_role_name            = "${local.name}-node"
      iam_role_use_name_prefix = false

      iam_role_additional_policies = {
        ssm = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
      }

      block_device_mappings = {
        xvda = {
          device_name = "/dev/xvda"
          ebs = {
            volume_size           = var.node_disk_size_gb
            volume_type           = "gp3"
            encrypted             = true
            delete_on_termination = true
          }
        }
      }

      update_config = {
        max_unavailable = 1
      }

      labels = {
        "${local.name}/node-group" = "general"
      }
    }
  }

  tags = local.tags
}
