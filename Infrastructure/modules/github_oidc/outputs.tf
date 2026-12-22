output "plan_role_arn" {
  description = "Role for read-only plans (GitHub variable AWS_PLAN_ROLE_ARN)"
  value       = aws_iam_role.plan.arn
}

output "deploy_role_arns" {
  description = "Deploy role per environment (GitHub variables AWS_<ENV>_DEPLOY_ROLE_ARN)"
  value       = { for env, role in aws_iam_role.deploy : env => role.arn }
}
