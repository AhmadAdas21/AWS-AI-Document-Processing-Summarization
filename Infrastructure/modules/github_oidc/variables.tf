variable "github_repository" {
  description = "GitHub repository allowed to sign in, as owner/name"
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "github_repository must look like owner/name."
  }
}

variable "name_prefix" {
  description = "Project prefix; environments are named <prefix>-<environment>, e.g. ai-doc"
  type        = string
}

variable "environments" {
  description = "Environments that get a deploy role; each needs a GitHub environment of the same name"
  type        = list(string)
  default     = ["dev", "prod"]
}

variable "deploy_branch" {
  description = "Branch whose runs may use the plan role (in addition to pull requests)"
  type        = string
  default     = "main"
}

variable "state_bucket_arn" {
  description = "ARN of the Terraform remote-state bucket"
  type        = string
}

variable "create_oidc_provider" {
  description = "Create the GitHub OIDC identity provider; set to false if the account already has one"
  type        = bool
  default     = true
}
