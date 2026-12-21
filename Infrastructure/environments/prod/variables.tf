variable "aws_region" {
  description = "AWS region to deploy into (must match the state bucket region in backend.tf)"
  type        = string
  default     = "eu-central-1"
}

variable "project_name" {
  description = "Short project name used as the resource name prefix"
  type        = string
  default     = "ai-doc"
}

variable "environment" {
  description = "Deployment environment name"
  type        = string
  default     = "prod"
}

variable "upload_url_expiry_seconds" {
  description = "Lifetime of a pre-signed upload URL"
  type        = number
  default     = 900
}

variable "max_upload_bytes" {
  description = "Maximum accepted document size in bytes"
  type        = number
  default     = 20971520 # 20 MiB
}

variable "upload_retention_days" {
  description = "Delete uploaded documents after this many days; null keeps them forever"
  type        = number
  default     = null
}

variable "cors_allowed_origins" {
  description = "Browser origins allowed to upload directly to the bucket"
  type        = list(string)
  default     = []
}

variable "api_authorization_type" {
  description = "Authorization for API routes: AWS_IAM or NONE"
  type        = string
  default     = "AWS_IAM"
}

variable "log_retention_days" {
  description = "Retention of Lambda and API log groups"
  type        = number
  default     = 90
}
