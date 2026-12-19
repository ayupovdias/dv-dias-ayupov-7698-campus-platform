resource "helm_release" "aws_load_balancer_controller" {
  name       = "${local.name}-lbc"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "3.8.0"
  namespace  = "kube-system"
  timeout    = 600

  values = [
    yamlencode({
      fullnameOverride            = "${local.name}-lbc"
      clusterName                 = module.eks.cluster_name
      region                      = var.region
      vpcId                       = module.vpc.vpc_id
      replicaCount                = 2
      enableServiceMutatorWebhook = false
      serviceAccount = {
        create = true
        name   = "${local.name}-lbc"
      }
      resources = {
        requests = { cpu = "50m", memory = "96Mi" }
        limits   = { memory = "256Mi" }
      }
    })
  ]

  depends_on = [module.eks, module.lbc_pod_identity]
}

resource "helm_release" "metrics_server" {
  name       = "${local.name}-metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = "3.14.0"
  namespace  = "kube-system"
  timeout    = 600

  values = [
    yamlencode({
      fullnameOverride = "${local.name}-metrics-server"
      resources = {
        requests = { cpu = "50m", memory = "64Mi" }
        limits   = { memory = "256Mi" }
      }
    })
  ]

  depends_on = [helm_release.aws_load_balancer_controller]
}

resource "helm_release" "external_secrets" {
  name             = "${local.name}-external-secrets"
  repository       = "https://charts.external-secrets.io"
  chart            = "external-secrets"
  version          = "2.15.0"
  namespace        = local.namespaces.external_secrets
  create_namespace = true
  timeout          = 600

  values = [
    yamlencode({
      fullnameOverride = "${local.name}-external-secrets"
      installCRDs      = true
      serviceAccount = {
        create = true
        name   = "${local.name}-external-secrets"
      }
      resources = {
        requests = { cpu = "20m", memory = "64Mi" }
        limits   = { memory = "256Mi" }
      }
    })
  ]

  depends_on = [helm_release.aws_load_balancer_controller, module.external_secrets_pod_identity]
}

resource "helm_release" "fluent_bit" {
  name             = "${local.name}-fluent-bit"
  repository       = "https://fluent.github.io/helm-charts"
  chart            = "fluent-bit"
  version          = "0.59.1"
  namespace        = local.namespaces.logging
  create_namespace = true
  timeout          = 600

  values = [
    templatefile("${path.module}/values/fluent-bit.yaml.tftpl", {
      name      = local.name
      region    = var.region
      log_group = aws_cloudwatch_log_group.containers.name
    })
  ]

  depends_on = [helm_release.aws_load_balancer_controller, module.fluent_bit_pod_identity]
}

resource "helm_release" "kube_prometheus_stack" {
  name             = "${local.name}-monitoring"
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  version          = "96.8.1"
  namespace        = local.namespaces.monitoring
  create_namespace = true
  timeout          = 900
  wait             = false

  values = [
    templatefile("${path.module}/values/kube-prometheus-stack.yaml.tftpl", {
      name = local.name
    })
  ]

  depends_on = [helm_release.aws_load_balancer_controller, helm_release.external_secrets]
}
