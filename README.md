# Terraform GCP Cloud Run Laravel

Terraformを使用して、Google Cloud Platform（GCP）上にLaravelアプリケーションの実行環境を構築するInfrastructure as Code（IaC）プロジェクトです。

Cloud Run、Cloud SQL、Secret Manager、Artifact Registryを組み合わせた構成を、Terraformで管理します。

## Architecture

```text
                  Internet
                     |
                     v
              Google Cloud Run
               Laravel App
                     |
          +----------+----------+
          |                     |
          v                     v
      Cloud SQL            Secret Manager
      MySQL 8.0             APP_KEY
                            DB_PASSWORD

          Cloud Run Job
          Laravel Migration
          php artisan migrate --force

          Artifact Registry
          Docker Image
```

## Technology Stack

| Category | Technology |
|---|---|
| Cloud Provider | Google Cloud Platform |
| Infrastructure as Code | Terraform |
| Container Platform | Cloud Run |
| Container Registry | Artifact Registry |
| Database | Cloud SQL for MySQL 8.0 |
| Secret Management | Secret Manager |
| Application | Laravel |
| Runtime | Docker |
| Migration | Cloud Run Jobs |

## Infrastructure Resources

Terraformで以下のリソースを作成します。

- Google Cloud APIs
- Artifact Registry
- Secret Manager
  - Laravel APP_KEY
  - Database Password
- Cloud SQL
  - MySQL 8.0
  - Laravel Database
  - Laravel Database User
- Service Account
- IAM Permissions
  - Cloud SQL Client
  - Secret Manager Secret Accessor
- Cloud Run Service
- Cloud Run Service IAM
- Cloud Run Job
  - Laravel Database Migration

## Configuration

| Item | Value |
|---|---|
| Region | asia-northeast1 |
| Cloud Run Service | laravel-app |
| Artifact Registry | laravel-repo |
| Database | MySQL 8.0 |
| Database Name | laravel_db |
| Database User | laravel_user |
| Container Port | 8000 |

## Prerequisites

以下のツールが必要です。

- Google Cloud SDK
- Terraform >= 1.5.0
- Docker
- PHP（Laravel APP_KEY生成用）
- Google Cloud Project with Billing enabled

## Setup

### 1. Google Cloud Authentication

```bash
gcloud auth login

gcloud auth application-default login

gcloud config set project YOUR_PROJECT_ID
```

### 2. Set Environment Variables

```bash
export TF_VAR_project_id="YOUR_PROJECT_ID"

export TF_VAR_db_password="$(openssl rand -base64 32)"

export TF_VAR_app_key="$(php artisan key:generate --show)"
```

Laravel APP_KEYはLaravelプロジェクトのディレクトリで生成してください。

生成した秘密情報は安全に保管してください。

### 3. Initialize Terraform

```bash
terraform init

terraform fmt

terraform validate
```

### 4. Create Artifact Registry

```bash
terraform apply -target=google_artifact_registry_repository.laravel
```

### 5. Build and Push Docker Image

```bash
gcloud auth configure-docker asia-northeast1-docker.pkg.dev
```

```bash
docker build \
  -t asia-northeast1-docker.pkg.dev/YOUR_PROJECT_ID/laravel-repo/app:latest .
```

```bash
docker push \
  asia-northeast1-docker.pkg.dev/YOUR_PROJECT_ID/laravel-repo/app:latest
```

### 6. Deploy Infrastructure

```bash
terraform apply
```

### 7. Execute Database Migration

```bash
gcloud run jobs execute laravel-migration-job \
  --region asia-northeast1 \
  --project YOUR_PROJECT_ID \
  --wait
```

### 8. Get Cloud Run URL

```bash
terraform output cloud_run_url
```

## Security

- Secret Manager is used to manage Laravel APP_KEY and database passwords.
- A dedicated Service Account is used for Cloud Run.
- IAM permissions are assigned to the application Service Account.
- Laravel debug mode is disabled in production.
- Sensitive Terraform variable files and state files are excluded from Git.

**Note:** Terraform state contains sensitive information. Use a secured remote backend such as Google Cloud Storage (GCS) with appropriate access controls.

## Cleanup

To delete the infrastructure:

```bash
terraform destroy
```

**Warning:** This command deletes the managed infrastructure, including Cloud SQL. Back up any required data before execution.

## Purpose

This project demonstrates practical Infrastructure as Code skills using Terraform and Google Cloud Platform.

It is a personal cloud infrastructure learning project.
