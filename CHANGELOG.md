# Changelog

All important changes of the Art Exhibitions platform are listed here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.1.0]

### Added

- Art exhibitions theme: exhibitions with title, artist, venue, dates and a poster.
- Password policy from the variant: minimum 16 characters, symbol not required.
- CI gates: ruff, pytest, gitleaks, pip-audit, Trivy config, Trivy image, password policy check.
- Terraform: remote state, VPC 10.37.0.0/16, EKS 1.36 with two nodes, ECR, S3 with a 7 day backup
  lifecycle, Secrets Manager placeholders, EKS Pod Identity roles, GitHub OIDC role, add-ons
  (load balancer controller, External Secrets, Fluent Bit, kube-prometheus-stack, metrics-server).
- Kubernetes: app Deployment, HPA at 60 % CPU, PostgreSQL 18 StatefulSet with roles and
  passwordcheck, NetworkPolicy, ALB Ingress, backup CronJob at 04:45 UTC, alert rules, dashboard.
- CD to staging on every merge, release to prod after approval, rollback workflow.
