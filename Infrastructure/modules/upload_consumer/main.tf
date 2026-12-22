# Lambda that consumes upload events from SQS and moves documents through
# their status lifecycle. Only the infrastructure lives here; the handler code
# is in src/ (see var.handler).

locals {
  function_name = "${var.name_prefix}-upload-consumer"
}

data "archive_file" "lambda" {
  type             = "zip"
  source_dir       = var.source_dir
  output_path      = var.package_output_path
  output_file_mode = "0644" # same zip, and hash, on Windows and Linux
  excludes         = ["**/__pycache__/**", "**/*.pyc"]
}

# ---------------------------------------------------------------------------
# IAM: least privilege
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "assume_lambda" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${local.function_name}-role"
  assume_role_policy = data.aws_iam_policy_document.assume_lambda.json
}

data "aws_iam_policy_document" "lambda" {
  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.lambda.arn}:*"]
  }

  statement {
    sid = "ConsumeUploadEvents"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:ChangeMessageVisibility",
      "sqs:GetQueueAttributes",
    ]
    resources = [var.queue_arn]
  }

  statement {
    sid       = "ReadAndUpdateDocumentRecords"
    actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
    resources = [var.documents_table_arn]
  }

  # GetObject also allows HeadObject (checking the uploaded size and type).
  statement {
    sid       = "ReadUploadedDocuments"
    actions   = ["s3:GetObject"]
    resources = ["${var.documents_bucket_arn}/${var.upload_prefix}/*"]
  }

  # Phase 4: the consumer starts one workflow execution per uploaded document.
  dynamic "statement" {
    for_each = var.state_machine_arn == null ? [] : [var.state_machine_arn]

    content {
      sid       = "StartDocumentProcessing"
      actions   = ["states:StartExecution"]
      resources = [statement.value]
    }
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

resource "aws_iam_role_policy" "lambda" {
  name   = "${local.function_name}-policy"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda.json
}

# ---------------------------------------------------------------------------
# Function
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_function" "consumer" {
  function_name    = local.function_name
  description      = "Consumes S3 upload events from SQS and updates document status"
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.12"
  architectures    = ["arm64"]
  handler          = var.handler
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  memory_size      = var.memory_size
  timeout          = var.timeout_seconds

  environment {
    variables = merge(
      {
        DOCUMENTS_BUCKET = var.documents_bucket_name
        DOCUMENTS_TABLE  = var.documents_table_name
        UPLOAD_PREFIX    = var.upload_prefix
      },
      var.state_machine_arn == null ? {} : { STATE_MACHINE_ARN = var.state_machine_arn },
    )
  }

  tracing_config {
    mode = var.enable_tracing ? "Active" : "PassThrough"
  }

  logging_config {
    log_format            = "JSON"
    log_group             = aws_cloudwatch_log_group.lambda.name
    application_log_level = "INFO"
    system_log_level      = "WARN"
  }

  depends_on = [aws_iam_role_policy.lambda]
}

# ---------------------------------------------------------------------------
# SQS -> Lambda
# ---------------------------------------------------------------------------

resource "aws_lambda_event_source_mapping" "upload_events" {
  event_source_arn                   = var.queue_arn
  function_name                      = aws_lambda_function.consumer.arn
  batch_size                         = var.batch_size
  maximum_batching_window_in_seconds = var.maximum_batching_window_in_seconds

  # The handler returns {"batchItemFailures": [{"itemIdentifier": <messageId>}]}
  # so only failed messages are retried instead of the whole batch.
  function_response_types = ["ReportBatchItemFailures"]

  scaling_config {
    maximum_concurrency = var.maximum_concurrency
  }

  depends_on = [aws_iam_role_policy.lambda]
}
