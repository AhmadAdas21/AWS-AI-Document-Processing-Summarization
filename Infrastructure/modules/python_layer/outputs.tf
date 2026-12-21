output "layer_arn" {
  description = "Versioned ARN of the Lambda layer"
  value       = aws_lambda_layer_version.this.arn
}
