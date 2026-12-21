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

variable "layer_arns" {
  description = "Lambda layers with third-party dependencies (e.g. PDF/DOCX parsers, the Anthropic SDK)"
  type        = list(string)
  default     = []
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
  description = "Key prefix of original uploads"
  type        = string
  default     = "uploads"
}

variable "extracted_prefix" {
  description = "Key prefix for extracted plain text"
  type        = string
  default     = "extracted"
}

variable "summaries_prefix" {
  description = "Key prefix for generated summaries"
  type        = string
  default     = "summaries"
}

# --- extract-text -----------------------------------------------------------

variable "extract_handler" {
  description = "Python handler of the extraction function, as module.path.function"
  type        = string
  default     = "doc_processing.handlers.extract_text.handler"
}

variable "extract_timeout_seconds" {
  description = "Timeout of the extraction function"
  type        = number
  default     = 120
}

variable "extract_memory_size" {
  description = "Memory (MB) of the extraction function; parsing large PDFs is memory hungry"
  type        = number
  default     = 1024
}

# --- summarize --------------------------------------------------------------

variable "summarize_handler" {
  description = "Python handler of the summarization function, as module.path.function"
  type        = string
  default     = "doc_processing.handlers.summarize.handler"
}

variable "summarize_timeout_seconds" {
  description = "Timeout of the summarization function (large documents need several model calls)"
  type        = number
  default     = 300

  validation {
    condition     = var.summarize_timeout_seconds >= 1 && var.summarize_timeout_seconds <= 900
    error_message = "summarize_timeout_seconds must be between 1 and 900."
  }
}

variable "summarize_memory_size" {
  description = "Memory (MB) of the summarization function"
  type        = number
  default     = 512
}

variable "bedrock_model_id" {
  description = "Claude model ID on Amazon Bedrock (bedrock-mantle), e.g. anthropic.claude-opus-5-5"
  type        = string
  default     = "anthropic.claude-opus-5-5"

  validation {
    condition     = startswith(var.bedrock_model_id, "anthropic.")
    error_message = "bedrock_model_id must be a Claude model ID with the anthropic. prefix."
  }
}

variable "summary_max_output_tokens" {
  description = "Upper bound for tokens generated per summarization request"
  type        = number
  default     = 16000
}

# --- shared -----------------------------------------------------------------

variable "log_retention_days" {
  description = "Retention of the Lambda log groups"
  type        = number
  default     = 14
}

variable "alarm_actions" {
  description = "ARNs (e.g. SNS topics) notified when a function reports errors"
  type        = list(string)
  default     = []
}

variable "enable_tracing" {
  description = "Record AWS X-Ray traces"
  type        = bool
  default     = true
}
