locals {
  secrets = {
    "prod/postgres"      = "PostgreSQL passwords for prod: postgres, admin, app_rw, app_ro"
    "prod/app"           = "Application SECRET_KEY for prod"
    "staging/postgres"   = "PostgreSQL passwords for staging: postgres, admin, app_rw, app_ro"
    "staging/app"        = "Application SECRET_KEY for staging"
    "monitoring/grafana" = "Grafana admin user and password"
  }
}

resource "aws_secretsmanager_secret" "this" {
  for_each = local.secrets

  name                    = "${local.name}/${each.key}"
  description             = "${each.value}. The value is set by ops/seed-secrets.sh, never by Terraform."
  recovery_window_in_days = 0
}
