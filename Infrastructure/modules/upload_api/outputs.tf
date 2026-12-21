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

output "function_name" {
  description = "Name of the upload-url Lambda function"
  value       = aws_lambda_function.upload_url.function_name
}
