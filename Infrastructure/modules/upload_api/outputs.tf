output "api_endpoint" {
  description = "Base URL of the HTTP API"
  value       = aws_apigatewayv2_api.this.api_endpoint
}

output "upload_url_endpoint" {
  description = "Full URL of POST /documents/upload-url"
  value       = "${aws_apigatewayv2_api.this.api_endpoint}/documents/upload-url"
}

output "api_id" {
  description = "ID of the HTTP API (used in IAM policies for callers)"
  value       = aws_apigatewayv2_api.this.id
}

output "api_execution_arn" {
  description = "Execution ARN of the HTTP API (for Lambda invoke permissions)"
  value       = aws_apigatewayv2_api.this.execution_arn
}

output "authorizer_id" {
  description = "ID of the JWT authorizer (null unless authorization_type = JWT)"
  value       = one(aws_apigatewayv2_authorizer.jwt[*].id)
}

output "authorization_type" {
  description = "Authorization type applied to the API routes"
  value       = var.authorization_type
}

output "function_name" {
  description = "Name of the upload-url Lambda function"
  value       = aws_lambda_function.upload_url.function_name
}
