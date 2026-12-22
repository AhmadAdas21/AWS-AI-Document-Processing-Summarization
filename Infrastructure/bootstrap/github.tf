# GitHub Actions access (OIDC roles). See "CI/CD with GitHub Actions" in the README.

variable "github_repository" {
  description = "GitHub repository that runs the workflows, as owner/name; null skips the GitHub roles"
  type        = string
  default     = "AhmadAdas21/AWS-AI-Document-Processing-Summarization"
}

variable "project_name" {
  description = "Same as project_name in the environments"
  type        = string
  default     = "ai-doc"
}

variable "ci_environments" {
  description = "Environments that GitHub Actions deploys"
  type        = list(string)
  default     = ["dev", "prod"]
}

variable "create_github_oidc_provider" {
  description = "Set to false if the account already has the token.actions.githubusercontent.com identity provider"
  type        = bool
  default     = true
}

module "github_oidc" {
  source = "../modules/github_oidc"
  count  = var.github_repository == null ? 0 : 1

  github_repository    = var.github_repository
  name_prefix          = var.project_name
  environments         = var.ci_environments
  state_bucket_arn     = aws_s3_bucket.terraform_state.arn
  create_oidc_provider = var.create_github_oidc_provider
}

output "github_plan_role_arn" {
  description = "GitHub variable AWS_PLAN_ROLE_ARN"
  value       = one(module.github_oidc[*].plan_role_arn)
}

output "github_deploy_role_arns" {
  description = "GitHub variables AWS_DEV_DEPLOY_ROLE_ARN and AWS_PROD_DEPLOY_ROLE_ARN"
  value       = one(module.github_oidc[*].deploy_role_arns)
}
