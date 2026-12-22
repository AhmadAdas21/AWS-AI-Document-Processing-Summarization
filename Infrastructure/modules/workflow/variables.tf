variable "name_prefix" {
  description = "Prefix used to name resources, e.g. ai-doc-dev"
  type        = string
}

variable "documents_table_name" {
  description = "Name of the DynamoDB documents table"
  type        = string
}

variable "documents_table_arn" {
  description = "ARN of the DynamoDB documents table"
  type        = string
}

variable "extract_function_arn" {
  description = "ARN of the extract-text Lambda function"
  type        = string
}

variable "summarize_function_arn" {
  description = "ARN of the summarize Lambda function"
  type        = string
}

variable "extract_timeout_seconds" {
  description = "Timeout of the extract-text function (the task timeout adds 30 s)"
  type        = number
  default     = 120
}

variable "summarize_timeout_seconds" {
  description = "Timeout of the summarize function (the task timeout adds 30 s)"
  type        = number
  default     = 300
}

variable "workflow_timeout_seconds" {
  description = "Maximum duration of one execution, including retries"
  type        = number
  default     = 3600
}

variable "notification_emails" {
  description = "Email addresses subscribed to completion/failure events (each must confirm by email)"
  type        = list(string)
  default     = []
}

variable "log_retention_days" {
  description = "Retention of the execution log group"
  type        = number
  default     = 14
}

variable "alarm_actions" {
  description = "ARNs (e.g. SNS topics) notified when executions fail or time out"
  type        = list(string)
  default     = []
}

variable "enable_tracing" {
  description = "Record AWS X-Ray traces"
  type        = bool
  default     = true
}
