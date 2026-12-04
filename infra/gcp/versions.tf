terraform {
  required_version = ">= 1.5"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Recommended: keep state in GCS instead of locally. Create the bucket once,
  # then uncomment and run `terraform init -migrate-state`.
  # backend "gcs" {
  #   bucket = "YOUR_TF_STATE_BUCKET"
  #   prefix = "pii-anonymizer-api"
  # }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
