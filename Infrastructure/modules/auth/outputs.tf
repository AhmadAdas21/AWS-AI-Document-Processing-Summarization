output "user_pool_id" {
  description = "ID of the Cognito user pool"
  value       = aws_cognito_user_pool.this.id
}

output "user_pool_arn" {
  description = "ARN of the Cognito user pool"
  value       = aws_cognito_user_pool.this.arn
}

output "client_id" {
  description = "ID of the public app client (the JWT audience)"
  value       = aws_cognito_user_pool_client.api.id
}

output "issuer_url" {
  description = "Token issuer URL used by the JWT authorizer"
  value       = "https://${aws_cognito_user_pool.this.endpoint}"
}
