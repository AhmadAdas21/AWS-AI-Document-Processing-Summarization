variable "name_prefix" {
  description = "Prefix used to name resources, e.g. ai-doc-dev"
  type        = string
}

variable "documents_bucket_id" {
  description = "Name (ID) of the documents bucket that emits upload events"
  type        = string
}

variable "documents_bucket_arn" {
  description = "ARN of the documents bucket that emits upload events"
  type        = string
}

variable "upload_prefix" {
  description = "Only objects created under this key prefix produce events"
  type        = string
  default     = "uploads"
}

variable "visibility_timeout_seconds" {
  description = "How long a received message stays hidden; AWS recommends at least 6x the consumer Lambda timeout"
  type        = number
  default     = 180

  validation {
    condition     = var.visibility_timeout_seconds >= 0 && var.visibility_timeout_seconds <= 43200
    error_message = "visibility_timeout_seconds must be between 0 and 43200."
  }
}

variable "message_retention_seconds" {
  description = "How long unprocessed events stay in the queue"
  type        = number
  default     = 345600 # 4 days
}

variable "dlq_message_retention_seconds" {
  description = "How long failed events stay in the dead-letter queue (should exceed message_retention_seconds)"
  type        = number
  default     = 1209600 # 14 days, the SQS maximum
}

variable "max_receive_count" {
  description = "Receives (processing attempts) before an event is moved to the dead-letter queue"
  type        = number
  default     = 5

  validation {
    condition     = var.max_receive_count >= 1 && var.max_receive_count <= 1000
    error_message = "max_receive_count must be between 1 and 1000."
  }
}

variable "alarm_actions" {
  description = "ARNs (e.g. SNS topics) notified when the dead-letter queue alarm changes state"
  type        = list(string)
  default     = []
}
