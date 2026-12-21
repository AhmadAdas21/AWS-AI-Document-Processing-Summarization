variable "name_prefix" {
  description = "Prefix used to name resources, e.g. ai-doc-dev"
  type        = string
}

variable "source_dir" {
  description = "Directory containing the Python package to deploy (the repository's src/)"
  type        = string
}

variable "package_output_path" {
  description = "Where to write the Lambda zip package"
  type        = string
}

variable "handler" {
  description = "Python handler of the consumer, as module.path.function"
  type        = string
  default     = "doc_processing.handlers.upload_consumer.handler"
}

variable "queue_arn" {
  description = "ARN of the upload events queue to consume"
  type        = string
}

variable "documents_bucket_name" {
  description = "Name of the documents bucket"
  type        = string
}

variable "documents_bucket_arn" {
  description = "ARN of the documents bucket"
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

variable "upload_prefix" {
  description = "Key prefix under which client uploads are stored"
  type        = string
  default     = "uploads"
}

variable "state_machine_arn" {
  description = "ARN of the processing state machine the consumer starts (null until it is deployed)"
  type        = string
  default     = null
}

variable "timeout_seconds" {
  description = "Lambda timeout; the queue visibility timeout should be at least 6x this value"
  type        = number
  default     = 30
}

variable "memory_size" {
  description = "Lambda memory in MB"
  type        = number
  default     = 256
}

variable "batch_size" {
  description = "Maximum messages per invocation"
  type        = number
  default     = 10

  validation {
    condition     = var.batch_size >= 1 && var.batch_size <= 10000
    error_message = "batch_size must be between 1 and 10000."
  }
}

variable "maximum_batching_window_in_seconds" {
  description = "How long to wait to fill a batch (0 = invoke as soon as messages arrive)"
  type        = number
  default     = 0
}

variable "maximum_concurrency" {
  description = "Maximum concurrent invocations from the queue (2-1000); protects downstream services"
  type        = number
  default     = 5

  validation {
    condition     = var.maximum_concurrency >= 2 && var.maximum_concurrency <= 1000
    error_message = "maximum_concurrency must be between 2 and 1000."
  }
}

variable "log_retention_days" {
  description = "Retention of the Lambda log group"
  type        = number
  default     = 14
}

variable "enable_tracing" {
  description = "Record AWS X-Ray traces"
  type        = bool
  default     = true
}
