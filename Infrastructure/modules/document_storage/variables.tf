variable "name_prefix" {
  description = "Prefix used to name resources, e.g. ai-doc-dev"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,30}$", var.name_prefix))
    error_message = "name_prefix must be 2-31 lowercase letters, digits or hyphens."
  }
}

variable "retention_prefixes" {
  description = "Key prefixes whose objects expire after document_retention_days"
  type        = list(string)
  default     = ["uploads"]
}

variable "document_retention_days" {
  description = "Delete objects under retention_prefixes after this many days; null keeps them forever"
  type        = number
  default     = null
}

variable "cors_allowed_origins" {
  description = "Browser origins allowed to POST uploads directly to the bucket; empty disables CORS"
  type        = list(string)
  default     = []
}

variable "force_destroy" {
  description = "Allow terraform destroy to delete a non-empty bucket (use only for dev)"
  type        = bool
  default     = false
}
