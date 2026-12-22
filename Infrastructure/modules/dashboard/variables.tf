variable "name_prefix" {
  description = "Prefix used to name resources, e.g. ai-doc-dev"
  type        = string
}

variable "api_id" {
  description = "ID of the HTTP API"
  type        = string
}

variable "queue_name" {
  description = "Name of the upload events queue"
  type        = string
}

variable "dlq_name" {
  description = "Name of the dead-letter queue"
  type        = string
}

variable "table_name" {
  description = "Name of the DynamoDB documents table"
  type        = string
}

variable "state_machine_arn" {
  description = "ARN of the processing state machine; null leaves the workflow row out"
  type        = string
  default     = null
}

variable "api_functions" {
  description = "Lambda function names behind the API, keyed by upload-url, get-document, get-summary, retry-document or delete-document"
  type        = map(string)

  validation {
    condition     = length(setsubtract(keys(var.api_functions), ["upload-url", "get-document", "get-summary", "retry-document", "delete-document"])) == 0
    error_message = "api_functions has a key without a chart color; add it to api_function_colors in main.tf."
  }
}

variable "pipeline_functions" {
  description = "Lambda function names of the processing pipeline, keyed by upload-consumer, extract-text or summarize"
  type        = map(string)
  default     = {}

  validation {
    condition     = length(setsubtract(keys(var.pipeline_functions), ["upload-consumer", "extract-text", "summarize"])) == 0
    error_message = "pipeline_functions has a key without a chart color; add it to pipeline_function_colors in main.tf."
  }
}

variable "alarm_arns" {
  description = "CloudWatch alarms shown in the status row"
  type        = list(string)
  default     = []
}
