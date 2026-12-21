variable "name_prefix" {
  description = "Prefix used to name resources, e.g. ai-doc-dev"
  type        = string
}

variable "deletion_protection" {
  description = "Prevent the user pool from being deleted"
  type        = bool
  default     = false
}

variable "allow_self_signup" {
  description = "Let anyone create an account; false means only administrators create users"
  type        = bool
  default     = false
}

variable "allow_password_auth" {
  description = "Allow USER_PASSWORD_AUTH (handy for CLI testing); SRP is always allowed"
  type        = bool
  default     = false
}
