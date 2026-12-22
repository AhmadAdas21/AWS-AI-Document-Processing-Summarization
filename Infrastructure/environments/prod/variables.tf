variable "aws_region" {
  description = "AWS region to deploy into (must match the state bucket region in backend.tf)"
  type        = string
  default     = "eu-central-1"
}

variable "project_name" {
  description = "Short project name used as the resource name prefix"
  type        = string
  default     = "ai-doc"
}

variable "environment" {
  description = "Deployment environment name"
  type        = string
  default     = "prod"
}

variable "upload_url_expiry_seconds" {
  description = "Lifetime of a pre-signed upload URL"
  type        = number
  default     = 900
}

variable "max_upload_bytes" {
  description = "Maximum accepted document size in bytes"
  type        = number
  default     = 20971520 # 20 MiB
}

variable "document_retention_days" {
  description = "Delete uploads, extracted text and summaries after this many days; null keeps them forever"
  type        = number
  default     = null
}

variable "cors_allowed_origins" {
  description = "Browser origins allowed to upload directly to the bucket"
  type        = list(string)
  default     = []
}

variable "api_authorization_type" {
  description = "Authorization for API routes: AWS_IAM (SigV4), JWT (Cognito tokens) or NONE"
  type        = string
  default     = "AWS_IAM"
}

variable "log_retention_days" {
  description = "Retention of Lambda and API log groups"
  type        = number
  default     = 90
}

variable "enable_upload_consumer" {
  description = "Deploy the SQS consumer Lambda (requires its handler to exist in src/)"
  type        = bool
  default     = false
}

variable "upload_consumer_handler" {
  description = "Python handler of the upload consumer, as module.path.function"
  type        = string
  default     = "doc_processing.handlers.upload_consumer.handler"
}

variable "upload_consumer_timeout_seconds" {
  description = "Consumer Lambda timeout; the queue visibility timeout is set to 6x this value"
  type        = number
  default     = 30
}

variable "upload_consumer_max_concurrency" {
  description = "Maximum concurrent consumer invocations (2-1000)"
  type        = number
  default     = 5
}

variable "upload_events_max_receive_count" {
  description = "Processing attempts per upload event before it moves to the dead-letter queue"
  type        = number
  default     = 5
}

variable "alarm_actions" {
  description = "ARNs (e.g. SNS topics) notified by CloudWatch alarms"
  type        = list(string)
  default     = []
}

variable "enable_processing_layer" {
  description = "Create the dependencies layer from .build/processing_layer (build it first)"
  type        = bool
  default     = false
}

variable "enable_document_processing" {
  description = "Deploy the extract-text and summarize functions (requires their handlers in src/)"
  type        = bool
  default     = false
}

variable "bedrock_model_id" {
  description = "Claude model ID on Amazon Bedrock (bedrock-mantle endpoint)"
  type        = string
  default     = "anthropic.claude-opus-5-5"
}

variable "summary_max_output_tokens" {
  description = "Upper bound for tokens generated per summarization request"
  type        = number
  default     = 16000
}

variable "extract_timeout_seconds" {
  description = "Timeout of the extract-text function"
  type        = number
  default     = 120
}

variable "summarize_timeout_seconds" {
  description = "Timeout of the summarize function"
  type        = number
  default     = 300
}

variable "cognito_allow_self_signup" {
  description = "Let anyone create a Cognito account (only used with JWT authorization)"
  type        = bool
  default     = false
}

variable "cognito_allow_password_auth" {
  description = "Allow USER_PASSWORD_AUTH, e.g. to get tokens from the CLI (only used with JWT authorization)"
  type        = bool
  default     = false
}

variable "enable_documents_api" {
  description = "Deploy the document status, summary, retry and delete routes (requires their handlers in src/)"
  type        = bool
  default     = false
}

variable "notification_emails" {
  description = "Email addresses notified when documents complete or fail"
  type        = list(string)
  default     = []
}

variable "enable_tracing" {
  description = "Record AWS X-Ray traces for the Lambda functions and the workflow"
  type        = bool
  default     = true
}

variable "enable_dashboard" {
  description = "Create the CloudWatch dashboard"
  type        = bool
  default     = true
}
