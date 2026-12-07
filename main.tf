terraform {
  required_version = ">= 1.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

variable "project_id" { 
  type    = string 
  default = "third-index-273522" 
}
variable "region" { 
  type    = string 
  default = "asia-northeast1" 
}
variable "service_name" { 
  type    = string 
  default = "laravel-app" 
}

provider "google" {
  project = var.project_id
  region  = var.region
}

data "google_project" "project" {}

# ==========================================
# 1. Secret Manager (APP_KEY, DBパスワード)
# ==========================================
resource "google_secret_manager_secret" "db_password" {
  secret_id = "laravel-db-password"
  replication { 
    auto {} 
  }
}
resource "google_secret_manager_secret_version" "db_password_val" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = "SuperSecretPassword123!" 
}

resource "google_secret_manager_secret" "app_key" {
  secret_id = "laravel-app-key"
  replication { 
    auto {} 
  }
}
resource "google_secret_manager_secret_version" "app_key_val" {
  secret      = google_secret_manager_secret.app_key.id
  secret_data = "base64:PAtMMz89OWUlvIRnOPbJ7hSJNcUAafMw2qnl+dhq/bQ=" 
}

# ==========================================
# 2. Cloud SQL (MySQL)
# ==========================================
resource "google_sql_database_instance" "db_instance" {
  name             = "laravel-db-instance"
  database_version = "MYSQL_8_0"
  region           = var.region

  settings {
    tier = "db-f1-micro"
    ip_configuration {
      ipv4_enabled = true
    }
  }
  deletion_protection = false
}

resource "google_sql_database" "database" {
  name     = "laravel_db"
  instance = google_sql_database_instance.db_instance.name
}

resource "google_sql_user" "user" {
  name     = "laravel_user"
  instance = google_sql_database_instance.db_instance.name
  password = "SuperSecretPassword123!"
}

# ==========================================
# 3. IAM (権限付与)
# ==========================================
resource "google_project_iam_member" "cloudsql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${data.google_project.project.number}-compute@developer.gserviceaccount.com"
}

resource "google_project_iam_member" "secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${data.google_project.project.number}-compute@developer.gserviceaccount.com"
}

# ==========================================
# 4. Cloud Run Service (アプリ本体)
# ==========================================
resource "google_cloud_run_v2_service" "app" {
  name     = var.service_name
  location = var.region
  ingress  = "INGRESS_TRAFFIC_ALL"

  template {
    volumes {
      name = "cloudsql"
      cloud_sql_instance {
        instances = [google_sql_database_instance.db_instance.connection_name]
      }
    }

    containers {
      image = "asia-northeast1-docker.pkg.dev/${var.project_id}/laravel-repo/app:latest"

      ports {
        container_port = 8000
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "1Gi"
        }
      }

      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }

      env { 
        name  = "APP_ENV"
        value = "production" 
      }
      env { 
        name  = "APP_DEBUG"
        value = "true" 
      }
      env { 
        name  = "LOG_CHANNEL"
        value = "stderr" 
      }
      env { 
        name  = "DB_CONNECTION"
        value = "mysql" 
      }
      env { 
        name  = "DB_HOST"
        value = "127.0.0.1" 
      }
      env { 
        name  = "DB_SOCKET"
        value = "/cloudsql/${google_sql_database_instance.db_instance.connection_name}" 
      }
      env { 
        name  = "DB_PORT"
        value = "3306" 
      }
      env { 
        name  = "DB_DATABASE"
        value = google_sql_database.database.name 
      }
      env { 
        name  = "DB_USERNAME"
        value = google_sql_user.user.name 
      }

      env {
        name = "DB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.db_password.secret_id
            version = "latest"
          }
        }
      }
      env {
        name = "APP_KEY"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.app_key.secret_id
            version = "latest"
          }
        }
      }
    }
  }

  depends_on = [google_project_iam_member.secret_accessor]
}

resource "google_cloud_run_v2_service_iam_member" "public" {
  name     = google_cloud_run_v2_service.app.name
  location = google_cloud_run_v2_service.app.location
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# ==========================================
# 5. Cloud Run Job (マイグレーション用)
# ==========================================
resource "google_cloud_run_v2_job" "migration" {
  name     = "laravel-migration-job"
  location = var.region

  template {
    template {
      volumes {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [google_sql_database_instance.db_instance.connection_name]
        }
      }

      containers {
        image   = "asia-northeast1-docker.pkg.dev/${var.project_id}/laravel-repo/app:latest"
        command = ["php", "artisan", "migrate", "--force"]

        volume_mounts {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }

        env { 
          name  = "APP_ENV"
          value = "production" 
        }
        env { 
          name  = "APP_DEBUG"
          value = "true" 
        }
        env { 
          name  = "LOG_CHANNEL"
          value = "stderr" 
        }
        env { 
          name  = "DB_CONNECTION"
          value = "mysql" 
        }
        env { 
          name  = "DB_HOST"
          value = "127.0.0.1" 
        }
        env { 
          name  = "DB_SOCKET"
          value = "/cloudsql/${google_sql_database_instance.db_instance.connection_name}" 
        }
        env { 
          name  = "DB_DATABASE"
          value = google_sql_database.database.name 
        }
        env { 
          name  = "DB_USERNAME"
          value = google_sql_user.user.name 
        }

        env {
          name = "DB_PASSWORD"
          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.db_password.secret_id
              version = "latest"
            }
          }
        }
      }
    }
  }

  depends_on = [google_project_iam_member.secret_accessor]
}

# ==========================================
# 6. 出力
# ==========================================
output "url" {
  value = google_cloud_run_v2_service.app.uri
}