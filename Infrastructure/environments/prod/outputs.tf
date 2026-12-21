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

output "upload_queue_url" {
  description = "URL of the SQS queue that receives S3 upload events"
  value       = module.upload_queue.queue_url
}

output "upload_dlq_url" {
  description = "URL of the dead-letter queue for failed upload events"
  value       = module.upload_queue.dlq_url
}

output "upload_consumer_function_name" {
  description = "Name of the upload consumer Lambda (null while disabled)"
  value       = one(module.upload_consumer[*].function_name)
}

output "processing_layer_arn" {
  description = "ARN of the dependencies layer (null while disabled)"
  value       = one(module.processing_layer[*].layer_arn)
}

output "extract_function_name" {
  description = "Name of the extract-text Lambda (null while disabled)"
  value       = one(module.document_processing[*].extract_function_name)
}

output "summarize_function_name" {
  description = "Name of the summarize Lambda (null while disabled)"
  value       = one(module.document_processing[*].summarize_function_name)
}

output "state_machine_arn" {
  description = "ARN of the document processing state machine (null while disabled)"
  value       = one(module.workflow[*].state_machine_arn)
}

output "document_events_topic_arn" {
  description = "SNS topic with completion and failure events (null while disabled)"
  value       = one(module.workflow[*].document_events_topic_arn)
}

output "documents_api_functions" {
  description = "Lambda function per document route (null while disabled)"
  value       = one(module.documents_api[*].function_names)
}

output "cognito_user_pool_id" {
  description = "Cognito user pool ID (null unless api_authorization_type = JWT)"
  value       = one(module.auth[*].user_pool_id)
}

output "cognito_client_id" {
  description = "Cognito app client ID (null unless api_authorization_type = JWT)"
  value       = one(module.auth[*].client_id)
}

output "dashboard_url" {
  description = "Console link to the CloudWatch dashboard (null while disabled)"
  value       = one(module.dashboard[*].dashboard_url)
}
