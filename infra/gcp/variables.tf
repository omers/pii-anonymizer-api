variable "project_id" {
  description = "GCP project ID to deploy into."
  type        = string
}

variable "region" {
  description = "Region for Cloud Run and Artifact Registry."
  type        = string
  default     = "us-central1"
}

variable "service_name" {
  description = "Cloud Run service name."
  type        = string
  default     = "pii-anonymizer-api"
}

variable "repository_id" {
  description = "Artifact Registry Docker repository ID."
  type        = string
  default     = "pii-anonymizer"
}

variable "image" {
  description = "Full container image URI. If null, uses <region>-docker.pkg.dev/<project>/<repository_id>/<service_name>:<image_tag>."
  type        = string
  default     = null
}

variable "image_tag" {
  description = "Image tag used when `image` is null."
  type        = string
  default     = "latest"
}

variable "cpu" {
  description = "vCPUs per instance."
  type        = string
  default     = "2"
}

variable "memory" {
  description = "Memory per instance. en_core_web_lg needs ~1GB resident; 2Gi leaves headroom."
  type        = string
  default     = "2Gi"
}

variable "min_instances" {
  description = "Minimum instances. 0 = scale to zero (cold starts load the spaCy model, ~10-30s)."
  type        = number
  default     = 0
}

variable "max_instances" {
  description = "Maximum instances. Caps cost exposure since the service is unauthenticated."
  type        = number
  default     = 3
}

variable "concurrency" {
  description = "Max concurrent requests per instance."
  type        = number
  default     = 20
}

variable "request_timeout" {
  description = "Request timeout."
  type        = string
  default     = "60s"
}

variable "app_env" {
  description = "Plain (non-secret) environment variables for the app."
  type        = map(string)
  default = {
    ENVIRONMENT         = "production"
    LOG_LEVEL           = "INFO"
    DEFAULT_LANGUAGE    = "en"
    MAX_TEXT_LENGTH     = "10000"
    SUPPORTED_LANGUAGES = "en,es,fr,de,it"
    CORS_ORIGINS        = "*"
  }
}

variable "create_app_secrets" {
  description = "Generate ANONYMIZER_ENCRYPT_KEY and ANONYMIZER_HASH_SALT in Secret Manager and inject them. Needed for the ENCRYPT strategy and for stable HASH output."
  type        = bool
  default     = true
}

variable "deletion_protection" {
  description = "Prevent `terraform destroy` from deleting the Cloud Run service."
  type        = bool
  default     = true
}
