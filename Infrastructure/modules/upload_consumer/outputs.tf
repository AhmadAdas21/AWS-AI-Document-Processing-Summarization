output "function_name" {
  description = "Name of the upload consumer Lambda function"
  value       = aws_lambda_function.consumer.function_name
}

output "function_arn" {
  description = "ARN of the upload consumer Lambda function"
  value       = aws_lambda_function.consumer.arn
}
