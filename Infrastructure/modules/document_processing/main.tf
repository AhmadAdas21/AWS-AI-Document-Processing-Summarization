# Phase 3: text extraction and AI summarization Lambdas.
# Only the infrastructure lives here; the handler code is in src/ (see the
# *_handler variables). Phase 4 (Step Functions) invokes these functions.
#
#   uploads/<id>/source.*  --extract-text-->  extracted/<id>/...
#   extracted/<id>/...     --summarize----->  summaries/<id>/...  (+ DynamoDB)

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region

  extract_function_name   = "${var.name_prefix}-extract-text"
  summarize_function_name = "${var.name_prefix}-summarize"

  common_environment = {
    DOCUMENTS_BUCKET = var.documents_bucket_name
    DOCUMENTS_TABLE  = var.documents_table_name
    UPLOAD_PREFIX    = var.upload_prefix
    EXTRACTED_PREFIX = var.extracted_prefix
    SUMMARIES_PREFIX = var.summaries_prefix
  }
}

# One package of src/ shared by both functions.
data "archive_file" "lambda" {
  type             = "zip"
  source_dir       = var.source_dir
  output_path      = var.package_output_path
  output_file_mode = "0644" # same zip, and hash, on Windows and Linux
  excludes         = ["**/__pycache__/**", "**/*.pyc"]
}

data "aws_iam_policy_document" "assume_lambda" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

# ===========================================================================
# extract-text: reads the original upload, writes plain text to extracted/
# ===========================================================================

resource "aws_cloudwatch_log_group" "extract" {
  name              = "/aws/lambda/${local.extract_function_name}"
  retention_in_days = var.log_retention_days
}

resource "aws_iam_role" "extract" {
  name               = "${local.extract_function_name}-role"
  assume_role_policy = data.aws_iam_policy_document.assume_lambda.json
}

data "aws_iam_policy_document" "extract" {
  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.extract.arn}:*"]
  }

  statement {
    sid       = "ReadUploadedDocuments"
    actions   = ["s3:GetObject"]
    resources = ["${var.documents_bucket_arn}/${var.upload_prefix}/*"]
  }

  statement {
    sid       = "WriteExtractedText"
    actions   = ["s3:PutObject"]
    resources = ["${var.documents_bucket_arn}/${var.extracted_prefix}/*"]
  }

  statement {
    sid       = "ReadAndUpdateDocumentRecords"
    actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
    resources = [var.documents_table_arn]
  }

  # X-Ray actions do not support resource-level permissions.
  dynamic "statement" {
    for_each = var.enable_tracing ? [1] : []

    content {
      sid       = "WriteTraces"
      actions   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"]
      resources = ["*"]
    }
  }
}

resource "aws_iam_role_policy" "extract" {
  name   = "${local.extract_function_name}-policy"
  role   = aws_iam_role.extract.id
  policy = data.aws_iam_policy_document.extract.json
}

resource "aws_lambda_function" "extract" {
  function_name    = local.extract_function_name
  description      = "Extracts plain text from uploaded documents"
  role             = aws_iam_role.extract.arn
  runtime          = "python3.12"
  architectures    = ["arm64"]
  handler          = var.extract_handler
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  layers           = var.layer_arns
  memory_size      = var.extract_memory_size
  timeout          = var.extract_timeout_seconds

  environment {
    variables = local.common_environment
  }

  tracing_config {
    mode = var.enable_tracing ? "Active" : "PassThrough"
  }

  logging_config {
    log_format            = "JSON"
    log_group             = aws_cloudwatch_log_group.extract.name
    application_log_level = "INFO"
    system_log_level      = "WARN"
  }

  depends_on = [aws_iam_role_policy.extract]
}

# ===========================================================================
# summarize: reads extracted text, calls Claude on Amazon Bedrock, stores the
# summary in summaries/ and DynamoDB
# ===========================================================================

resource "aws_cloudwatch_log_group" "summarize" {
  name              = "/aws/lambda/${local.summarize_function_name}"
  retention_in_days = var.log_retention_days
}

resource "aws_iam_role" "summarize" {
  name               = "${local.summarize_function_name}-role"
  assume_role_policy = data.aws_iam_policy_document.assume_lambda.json
}

data "aws_iam_policy_document" "summarize" {
  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.summarize.arn}:*"]
  }

  statement {
    sid       = "ReadExtractedText"
    actions   = ["s3:GetObject"]
    resources = ["${var.documents_bucket_arn}/${var.extracted_prefix}/*"]
  }

  statement {
    sid       = "WriteSummaries"
    actions   = ["s3:PutObject"]
    resources = ["${var.documents_bucket_arn}/${var.summaries_prefix}/*"]
  }

  statement {
    sid       = "ReadAndUpdateDocumentRecords"
    actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
    resources = [var.documents_table_arn]
  }

  # Claude in Amazon Bedrock is served by the bedrock-mantle endpoint
  # (https://bedrock-mantle.<region>.api.aws/anthropic/v1/messages).
  # Inference is authorized on the Bedrock project ("workspace"); requests
  # without an anthropic-workspace-id header run in the account's default project.
  statement {
    sid       = "InvokeClaudeOnBedrock"
    actions   = ["bedrock-mantle:CreateInference"]
    resources = ["arn:aws:bedrock-mantle:${local.region}:${local.account_id}:project/*"]
  }

  # X-Ray actions do not support resource-level permissions.
  dynamic "statement" {
    for_each = var.enable_tracing ? [1] : []

    content {
      sid       = "WriteTraces"
      actions   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"]
      resources = ["*"]
    }
  }
}

resource "aws_iam_role_policy" "summarize" {
  name   = "${local.summarize_function_name}-policy"
  role   = aws_iam_role.summarize.id
  policy = data.aws_iam_policy_document.summarize.json
}

resource "aws_lambda_function" "summarize" {
  function_name    = local.summarize_function_name
  description      = "Summarizes extracted document text with Claude on Amazon Bedrock"
  role             = aws_iam_role.summarize.arn
  runtime          = "python3.12"
  architectures    = ["arm64"]
  handler          = var.summarize_handler
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  layers           = var.layer_arns
  memory_size      = var.summarize_memory_size
  timeout          = var.summarize_timeout_seconds

  environment {
    variables = merge(local.common_environment, {
      BEDROCK_MODEL_ID          = var.bedrock_model_id
      SUMMARY_MAX_OUTPUT_TOKENS = tostring(var.summary_max_output_tokens)
    })
  }

  tracing_config {
    mode = var.enable_tracing ? "Active" : "PassThrough"
  }

  logging_config {
    log_format            = "JSON"
    log_group             = aws_cloudwatch_log_group.summarize.name
    application_log_level = "INFO"
    system_log_level      = "WARN"
  }

  depends_on = [aws_iam_role_policy.summarize]
}

# ===========================================================================
# Alarms: any function error (unsupported, empty, encrypted or corrupted
# documents should be handled in code and marked FAILED, not raised)
# ===========================================================================

resource "aws_cloudwatch_metric_alarm" "errors" {
  for_each = {
    extract   = aws_lambda_function.extract.function_name
    summarize = aws_lambda_function.summarize.function_name
  }

  alarm_name          = "${each.value}-errors"
  alarm_description   = "Lambda ${each.value} reported errors"
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = each.value }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = var.alarm_actions
  ok_actions          = var.alarm_actions
}
