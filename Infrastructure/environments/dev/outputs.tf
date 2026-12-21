output "api_endpoint" {
  description = "Base URL of the HTTP API"
  value       = module.upload_api.api_endpoint
}

output "upload_url_endpoint" {
  description = "Full URL of POST /documents/upload-url"
  value       = module.upload_api.upload_url_endpoint
}

output "documents_bucket_name" {
  description = "Bucket that stores uploaded documents"
  value       = module.document_storage.bucket_name
}

output "documents_table_name" {
  description = "DynamoDB table that stores document records"
  value       = module.document_table.table_name
}

output "upload_function_name" {
  description = "Name of the upload-url Lambda function"
  value       = module.upload_api.function_name
}
