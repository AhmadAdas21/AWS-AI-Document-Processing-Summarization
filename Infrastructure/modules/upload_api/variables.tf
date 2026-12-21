variable "name_prefix" {
  description = "Prefix used to name resources, e.g. ai-doc-dev"
  type        = string
}

variable "source_dir" {
  description = "Directory containing the Python package to deploy (the repository's src/)"
  type        = string
}

variable "package_output_path" {
  description = "Where to write the Lambda zip package"
  type        = string
}

variable "documents_bucket_name" {
  description = "Name of the bucket clients upload documents to"
  type        = string
}

variable "documents_bucket_arn" {
  description = "ARN of the bucket clients upload documents to"
  type        = string
}

variable "documents_table_name" {
  description = "Name of the DynamoDB documents table"
  type        = string
}

variable "documents_table_arn" {
  description = "ARN of the DynamoDB documents table"
  type        = string
}

variable "upload_prefix" {
  description = "Key prefix under which client uploads are stored"
  type        = string
  default     = "uploads"
}

variable "upload_url_expiry_seconds" {
  description = "Lifetime of a pre-signed upload URL"
  type        = number
  default     = 900

  validation {
    condition     = var.upload_url_expiry_seconds >= 60 && var.upload_url_expiry_seconds <= 3600
    error_message = "upload_url_expiry_seconds must be between 60 and 3600."
  }
}

variable "max_upload_bytes" {
  description = "Maximum accepted document size in bytes"
  type        = number
  default     = 20971520 # 20 MiB

  validation {
    condition     = var.max_upload_bytes > 0 && var.max_upload_bytes <= 5368709120
    error_message = "max_upload_bytes must be between 1 byte and 5 GiB."
  }
}

variable "authorization_type" {
  description = "Route authorization: AWS_IAM (SigV4-signed requests) or NONE (open endpoint)"
  type        = string
  default     = "AWS_IAM"

  validation {
    condition     = contains(["AWS_IAM", "NONE"], var.authorization_type)
    error_message = "authorization_type must be AWS_IAM or NONE."
  }
}

variable "throttling_burst_limit" {
  description = "API Gateway burst limit for every route"
  type        = number
  default     = 20
}

variable "throttling_rate_limit" {
  description = "API Gateway steady-state requests per second for every route"
  type        = number
  default     = 10
}

variable "log_retention_days" {
  description = "Retention of the Lambda and API access log groups"
  type        = number
  default     = 14
}
