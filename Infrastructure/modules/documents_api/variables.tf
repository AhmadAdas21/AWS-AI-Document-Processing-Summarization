variable "name_prefix" {
  description = "Prefix used to name resources, e.g. ai-doc-dev"
  type        = string
}

variable "api_id" {
  description = "ID of the HTTP API the routes are added to"
  type        = string
}

variable "api_execution_arn" {
  description = "Execution ARN of the HTTP API"
  type        = string
}

variable "authorization_type" {
  description = "Route authorization: AWS_IAM, JWT or NONE (same as the upload route)"
  type        = string
}

variable "authorizer_id" {
  description = "JWT authorizer ID (only when authorization_type = JWT)"
  type        = string
  default     = null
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
  description = "Lambda layers with third-party dependencies"
  type        = list(string)
  default     = []
}

variable "handler_overrides" {
  description = "Replace default handlers, keyed by route name (get-document, get-summary, retry-document, delete-document)"
  type        = map(string)
  default     = {}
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
  description = "Key prefix of extracted text"
  type        = string
  default     = "extracted"
}

variable "summaries_prefix" {
  description = "Key prefix of summaries"
  type        = string
  default     = "summaries"
}

variable "state_machine_arn" {
  description = "ARN of the processing state machine (null until the workflow is deployed)"
  type        = string
  default     = null
}

variable "state_machine_name" {
  description = "Name of the processing state machine (for StopExecution on its executions)"
  type        = string
  default     = null
}

variable "log_retention_days" {
  description = "Retention of the Lambda log groups"
  type        = number
  default     = 14
}

variable "enable_tracing" {
  description = "Record AWS X-Ray traces"
  type        = bool
  default     = true
}
