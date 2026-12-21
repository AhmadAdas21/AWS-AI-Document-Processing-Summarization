output "table_name" {
  description = "Name of the documents table"
  value       = aws_dynamodb_table.documents.name
}

output "table_arn" {
  description = "ARN of the documents table"
  value       = aws_dynamodb_table.documents.arn
}
