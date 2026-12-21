output "extract_function_name" {
  description = "Name of the extract-text Lambda function"
  value       = aws_lambda_function.extract.function_name
}

output "extract_function_arn" {
  description = "ARN of the extract-text Lambda function"
  value       = aws_lambda_function.extract.arn
}

output "summarize_function_name" {
  description = "Name of the summarize Lambda function"
  value       = aws_lambda_function.summarize.function_name
}

output "summarize_function_arn" {
  description = "ARN of the summarize Lambda function"
  value       = aws_lambda_function.summarize.arn
}
