.PHONY: venv test lint fmt build up down logs infra-up seed-secrets platform deploy-staging deploy-prod rollback-prod backup restore-latest db-check policy-check teardown

TAG ?= $(shell git rev-parse HEAD)

venv:
	python3.12 -m venv .venv && .venv/bin/pip install -r requirements-dev.txt

test:
	.venv/bin/pytest -q

lint:
	.venv/bin/ruff check . && .venv/bin/ruff format --check .

fmt:
	.venv/bin/ruff format . && .venv/bin/ruff check --fix .
	terraform fmt -recursive terraform

build:
	docker build -t campus-app:dev .
	docker build -t campus-ops:dev ops

up:
	docker compose up --build -d

down:
	docker compose down

logs:
	docker compose logs -f app

infra-up:
	bash ops/infra-up.sh

seed-secrets:
	bash ops/seed-secrets.sh

platform:
	kubectl apply -k k8s/platform

deploy-staging:
	bash ops/deploy.sh staging $(TAG)

deploy-prod:
	bash ops/deploy.sh prod $(TAG)

rollback-prod:
	bash ops/rollback.sh prod

backup:
	bash ops/db-job.sh backup

restore-latest:
	bash ops/db-job.sh restore latest

db-check:
	bash ops/db-privileges-check.sh prod

policy-check:
	bash ops/check-password-policy.sh http://127.0.0.1:8000

teardown:
	bash ops/teardown.sh
