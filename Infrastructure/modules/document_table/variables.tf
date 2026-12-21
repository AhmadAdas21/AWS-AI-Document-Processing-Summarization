variable "name_prefix" {
  description = "Prefix used to name resources, e.g. ai-doc-dev"
  type        = string
}

variable "point_in_time_recovery" {
  description = "Enable continuous backups (point-in-time recovery)"
  type        = bool
  default     = false
}

variable "deletion_protection" {
  description = "Prevent the table from being deleted"
  type        = bool
  default     = false
}
