locals {
  name_prefix      = "${var.project_name}-${var.environment}"
  upload_prefix    = "uploads"
  extracted_prefix = "extracted"
  summaries_prefix = "summaries"
}

module "document_storage" {
  source = "../../modules/document_storage"

  name_prefix             = local.name_prefix
  retention_prefixes      = [local.upload_prefix, local.extracted_prefix, local.summaries_prefix]
  document_retention_days = var.document_retention_days
  cors_allowed_origins    = var.cors_allowed_origins
  force_destroy           = true
}

module "document_table" {
  source = "../../modules/document_table"

  name_prefix            = local.name_prefix
  point_in_time_recovery = false
  deletion_protection    = false
}

# Phase 4: Cognito users + JWT authorizer, only when api_authorization_type = "JWT".
module "auth" {
  source = "../../modules/auth"
  count  = var.api_authorization_type == "JWT" ? 1 : 0

  name_prefix         = local.name_prefix
  deletion_protection = false
  allow_self_signup   = var.cognito_allow_self_signup
  allow_password_auth = var.cognito_allow_password_auth
}

module "upload_api" {
  source = "../../modules/upload_api"

  name_prefix         = local.name_prefix
  source_dir          = "${path.root}/../../../src"
  package_output_path = "${path.root}/.build/upload_url.zip"

  documents_bucket_name = module.document_storage.bucket_name
  documents_bucket_arn  = module.document_storage.bucket_arn
  documents_table_name  = module.document_table.table_name
  documents_table_arn   = module.document_table.table_arn

  upload_prefix             = local.upload_prefix
  upload_url_expiry_seconds = var.upload_url_expiry_seconds
  max_upload_bytes          = var.max_upload_bytes
  authorization_type        = var.api_authorization_type
  jwt_issuer                = one(module.auth[*].issuer_url)
  jwt_audience              = module.auth[*].client_id
  cors_allowed_origins      = var.cors_allowed_origins
  log_retention_days        = var.log_retention_days
  enable_tracing            = var.enable_tracing
}

# ---------------------------------------------------------------------------
# Phase 2: event-driven processing
# ---------------------------------------------------------------------------

module "upload_queue" {
  source = "../../modules/upload_queue"

  name_prefix          = local.name_prefix
  documents_bucket_id  = module.document_storage.bucket_name
  documents_bucket_arn = module.document_storage.bucket_arn
  upload_prefix        = local.upload_prefix

  # AWS guidance: visibility timeout >= 6x the consumer Lambda timeout.
  visibility_timeout_seconds = 6 * var.upload_consumer_timeout_seconds
  max_receive_count          = var.upload_events_max_receive_count
  alarm_actions              = var.alarm_actions
}

# Disabled until the handler exists in src/ (set enable_upload_consumer = true).
# Events wait in the queue meanwhile and are processed once it is enabled.
module "upload_consumer" {
  source = "../../modules/upload_consumer"
  count  = var.enable_upload_consumer ? 1 : 0

  name_prefix         = local.name_prefix
  source_dir          = "${path.root}/../../../src"
  package_output_path = "${path.root}/.build/upload_consumer.zip"
  handler             = var.upload_consumer_handler

  queue_arn             = module.upload_queue.queue_arn
  state_machine_arn     = one(module.workflow[*].state_machine_arn)
  documents_bucket_name = module.document_storage.bucket_name
  documents_bucket_arn  = module.document_storage.bucket_arn
  documents_table_name  = module.document_table.table_name
  documents_table_arn   = module.document_table.table_arn
  upload_prefix         = local.upload_prefix

  timeout_seconds     = var.upload_consumer_timeout_seconds
  maximum_concurrency = var.upload_consumer_max_concurrency
  log_retention_days  = var.log_retention_days
  enable_tracing      = var.enable_tracing
}

# ---------------------------------------------------------------------------
# Phase 3: text extraction and AI summarization
# ---------------------------------------------------------------------------

# Third-party dependencies, built with scripts/build_lambda_layer.py into
# .build/processing_layer before enabling.
module "processing_layer" {
  source = "../../modules/python_layer"
  count  = var.enable_processing_layer ? 1 : 0

  layer_name          = "${local.name_prefix}-processing-deps"
  description         = "Dependencies of the extract-text and summarize functions"
  source_dir          = "${path.root}/.build/processing_layer"
  package_output_path = "${path.root}/.build/processing_layer.zip"
}

# Disabled until the handlers exist in src/ (set enable_document_processing = true).
module "document_processing" {
  source = "../../modules/document_processing"
  count  = var.enable_document_processing ? 1 : 0

  name_prefix         = local.name_prefix
  source_dir          = "${path.root}/../../../src"
  package_output_path = "${path.root}/.build/document_processing.zip"
  layer_arns          = module.processing_layer[*].layer_arn

  documents_bucket_name = module.document_storage.bucket_name
  documents_bucket_arn  = module.document_storage.bucket_arn
  documents_table_name  = module.document_table.table_name
  documents_table_arn   = module.document_table.table_arn
  upload_prefix         = local.upload_prefix
  extracted_prefix      = local.extracted_prefix
  summaries_prefix      = local.summaries_prefix

  bedrock_model_id          = var.bedrock_model_id
  summary_max_output_tokens = var.summary_max_output_tokens
  extract_timeout_seconds   = var.extract_timeout_seconds
  summarize_timeout_seconds = var.summarize_timeout_seconds

  log_retention_days = var.log_retention_days
  alarm_actions      = var.alarm_actions
  enable_tracing     = var.enable_tracing
}

# ---------------------------------------------------------------------------
# Phase 4: orchestration and public API
# ---------------------------------------------------------------------------

# Step Functions workflow: extract-text -> summarize, status updates, SNS events.
# Requires the Phase 3 functions, so it follows enable_document_processing.
module "workflow" {
  source = "../../modules/workflow"
  count  = var.enable_document_processing ? 1 : 0

  name_prefix          = local.name_prefix
  documents_table_name = module.document_table.table_name
  documents_table_arn  = module.document_table.table_arn

  extract_function_arn      = module.document_processing[0].extract_function_arn
  summarize_function_arn    = module.document_processing[0].summarize_function_arn
  extract_timeout_seconds   = var.extract_timeout_seconds
  summarize_timeout_seconds = var.summarize_timeout_seconds

  notification_emails = var.notification_emails
  log_retention_days  = var.log_retention_days
  alarm_actions       = var.alarm_actions
  enable_tracing      = var.enable_tracing
}

# GET/DELETE /documents/{document_id}, GET .../summary, POST .../retry.
# Disabled until the handlers exist in src/ (set enable_documents_api = true).
module "documents_api" {
  source = "../../modules/documents_api"
  count  = var.enable_documents_api ? 1 : 0

  name_prefix        = local.name_prefix
  api_id             = module.upload_api.api_id
  api_execution_arn  = module.upload_api.api_execution_arn
  authorization_type = module.upload_api.authorization_type
  authorizer_id      = module.upload_api.authorizer_id

  source_dir          = "${path.root}/../../../src"
  package_output_path = "${path.root}/.build/documents_api.zip"
  layer_arns          = module.processing_layer[*].layer_arn

  documents_bucket_name = module.document_storage.bucket_name
  documents_bucket_arn  = module.document_storage.bucket_arn
  documents_table_name  = module.document_table.table_name
  documents_table_arn   = module.document_table.table_arn
  upload_prefix         = local.upload_prefix
  extracted_prefix      = local.extracted_prefix
  summaries_prefix      = local.summaries_prefix

  state_machine_arn  = one(module.workflow[*].state_machine_arn)
  state_machine_name = one(module.workflow[*].state_machine_name)

  log_retention_days = var.log_retention_days
  enable_tracing     = var.enable_tracing
}

# ---------------------------------------------------------------------------
# Phase 5: observability
# ---------------------------------------------------------------------------

# Follows the enable_* switches: parts that are not deployed are left out.
module "dashboard" {
  source = "../../modules/dashboard"
  count  = var.enable_dashboard ? 1 : 0

  name_prefix       = local.name_prefix
  api_id            = module.upload_api.api_id
  queue_name        = module.upload_queue.queue_name
  dlq_name          = module.upload_queue.dlq_name
  table_name        = module.document_table.table_name
  state_machine_arn = one(module.workflow[*].state_machine_arn)

  api_functions = merge(
    { upload-url = module.upload_api.function_name },
    module.documents_api[*].function_names...
  )
  pipeline_functions = merge(concat(
    [for consumer in module.upload_consumer : { upload-consumer = consumer.function_name }],
    [for processing in module.document_processing : {
      extract-text = processing.extract_function_name
      summarize    = processing.summarize_function_name
    }],
  )...)

  alarm_arns = concat(
    module.upload_queue.alarm_arns,
    flatten(module.document_processing[*].alarm_arns),
    flatten(module.workflow[*].alarm_arns),
  )
}
