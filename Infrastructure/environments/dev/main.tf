locals {
  name_prefix   = "${var.project_name}-${var.environment}"
  upload_prefix = "uploads"
}

module "document_storage" {
  source = "../../modules/document_storage"

  name_prefix           = local.name_prefix
  upload_prefix         = local.upload_prefix
  upload_retention_days = var.upload_retention_days
  cors_allowed_origins  = var.cors_allowed_origins
  force_destroy         = true
}

module "document_table" {
  source = "../../modules/document_table"

  name_prefix            = local.name_prefix
  point_in_time_recovery = false
  deletion_protection    = false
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
  log_retention_days        = var.log_retention_days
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
  documents_bucket_name = module.document_storage.bucket_name
  documents_bucket_arn  = module.document_storage.bucket_arn
  documents_table_name  = module.document_table.table_name
  documents_table_arn   = module.document_table.table_arn
  upload_prefix         = local.upload_prefix

  timeout_seconds     = var.upload_consumer_timeout_seconds
  maximum_concurrency = var.upload_consumer_max_concurrency
  log_retention_days  = var.log_retention_days
}
