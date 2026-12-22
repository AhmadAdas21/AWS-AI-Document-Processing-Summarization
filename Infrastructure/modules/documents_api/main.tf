# Phase 4: public document routes on the existing HTTP API.
# One Lambda function (with its own least-privilege role) per route.
# Only the infrastructure lives here; the handler code is in src/.

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  table_arn  = var.documents_table_arn
  bucket_arn = var.documents_bucket_arn

  state_machine_enabled = var.state_machine_arn != null
  executions_arn = local.state_machine_enabled ? (
    "arn:aws:states:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:execution:${var.state_machine_name}:*"
  ) : null

  # Every statement has the same shape; s3_prefixes adds an s3:prefix condition.
  routes = {
    get-document = {
      route_key   = "GET /documents/{document_id}"
      handler     = "doc_processing.handlers.get_document.handler"
      description = "Returns document metadata and processing status"
      timeout     = 10
      statements = [
        { sid = "ReadDocumentRecords", actions = ["dynamodb:GetItem"], resources = [local.table_arn], s3_prefixes = [] },
      ]
    }

    get-summary = {
      route_key   = "GET /documents/{document_id}/summary"
      handler     = "doc_processing.handlers.get_summary.handler"
      description = "Returns the generated summary of a completed document"
      timeout     = 10
      statements = [
        { sid = "ReadDocumentRecords", actions = ["dynamodb:GetItem"], resources = [local.table_arn], s3_prefixes = [] },
        { sid = "ReadSummaries", actions = ["s3:GetObject"], resources = ["${local.bucket_arn}/${var.summaries_prefix}/*"], s3_prefixes = [] },
      ]
    }

    retry-document = {
      route_key   = "POST /documents/{document_id}/retry"
      handler     = "doc_processing.handlers.retry_document.handler"
      description = "Restarts processing of a failed document"
      timeout     = 10
      statements = concat(
        [
          { sid = "ReadAndUpdateDocumentRecords", actions = ["dynamodb:GetItem", "dynamodb:UpdateItem"], resources = [local.table_arn], s3_prefixes = [] },
        ],
        local.state_machine_enabled ? [
          { sid = "StartProcessing", actions = ["states:StartExecution"], resources = [var.state_machine_arn], s3_prefixes = [] },
        ] : [],
      )
    }

    delete-document = {
      route_key   = "DELETE /documents/{document_id}"
      handler     = "doc_processing.handlers.delete_document.handler"
      description = "Deletes a document, its derived files and its record"
      timeout     = 30
      statements = concat(
        [
          { sid = "ReadAndDeleteDocumentRecords", actions = ["dynamodb:GetItem", "dynamodb:DeleteItem"], resources = [local.table_arn], s3_prefixes = [] },
          {
            sid     = "DeleteDocumentFiles"
            actions = ["s3:DeleteObject"]
            resources = [
              "${local.bucket_arn}/${var.upload_prefix}/*",
              "${local.bucket_arn}/${var.extracted_prefix}/*",
              "${local.bucket_arn}/${var.summaries_prefix}/*",
            ]
            s3_prefixes = []
          },
          {
            sid         = "ListDocumentFiles"
            actions     = ["s3:ListBucket"]
            resources   = [local.bucket_arn]
            s3_prefixes = ["${var.upload_prefix}/*", "${var.extracted_prefix}/*", "${var.summaries_prefix}/*"]
          },
        ],
        local.state_machine_enabled ? [
          { sid = "StopRunningProcessing", actions = ["states:StopExecution"], resources = [local.executions_arn], s3_prefixes = [] },
        ] : [],
      )
    }
  }

  route_names = toset(keys(local.routes))

  environment = merge(
    {
      DOCUMENTS_BUCKET = var.documents_bucket_name
      DOCUMENTS_TABLE  = var.documents_table_name
      UPLOAD_PREFIX    = var.upload_prefix
      EXTRACTED_PREFIX = var.extracted_prefix
      SUMMARIES_PREFIX = var.summaries_prefix
    },
    local.state_machine_enabled ? { STATE_MACHINE_ARN = var.state_machine_arn } : {},
  )
}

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

# ---------------------------------------------------------------------------
# Per-route Lambda function
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "route" {
  for_each = local.route_names

  name              = "/aws/lambda/${var.name_prefix}-${each.key}"
  retention_in_days = var.log_retention_days
}

resource "aws_iam_role" "route" {
  for_each = local.route_names

  name               = "${var.name_prefix}-${each.key}-role"
  assume_role_policy = data.aws_iam_policy_document.assume_lambda.json
}

data "aws_iam_policy_document" "route" {
  for_each = local.route_names

  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.route[each.key].arn}:*"]
  }

  dynamic "statement" {
    for_each = local.routes[each.key].statements

    content {
      sid       = statement.value.sid
      actions   = statement.value.actions
      resources = statement.value.resources

      dynamic "condition" {
        for_each = length(statement.value.s3_prefixes) > 0 ? [statement.value.s3_prefixes] : []

        content {
          test     = "StringLike"
          variable = "s3:prefix"
          values   = condition.value
        }
      }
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

resource "aws_iam_role_policy" "route" {
  for_each = local.route_names

  name   = "${var.name_prefix}-${each.key}-policy"
  role   = aws_iam_role.route[each.key].id
  policy = data.aws_iam_policy_document.route[each.key].json
}

resource "aws_lambda_function" "route" {
  for_each = local.route_names

  function_name    = "${var.name_prefix}-${each.key}"
  description      = local.routes[each.key].description
  role             = aws_iam_role.route[each.key].arn
  runtime          = "python3.12"
  architectures    = ["arm64"]
  handler          = lookup(var.handler_overrides, each.key, local.routes[each.key].handler)
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  layers           = var.layer_arns
  memory_size      = 256
  timeout          = local.routes[each.key].timeout

  environment {
    variables = local.environment
  }

  tracing_config {
    mode = var.enable_tracing ? "Active" : "PassThrough"
  }

  logging_config {
    log_format            = "JSON"
    log_group             = aws_cloudwatch_log_group.route[each.key].name
    application_log_level = "INFO"
    system_log_level      = "WARN"
  }

  depends_on = [aws_iam_role_policy.route]
}

# ---------------------------------------------------------------------------
# API Gateway wiring
# ---------------------------------------------------------------------------

resource "aws_apigatewayv2_integration" "route" {
  for_each = local.route_names

  api_id                 = var.api_id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.route[each.key].invoke_arn
  payload_format_version = "2.0"
  timeout_milliseconds   = local.routes[each.key].timeout * 1000
}

resource "aws_apigatewayv2_route" "route" {
  for_each = local.route_names

  api_id             = var.api_id
  route_key          = local.routes[each.key].route_key
  target             = "integrations/${aws_apigatewayv2_integration.route[each.key].id}"
  authorization_type = var.authorization_type
  authorizer_id      = var.authorizer_id
}

resource "aws_lambda_permission" "route" {
  for_each = local.route_names

  statement_id  = "AllowApiGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.route[each.key].function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${var.api_execution_arn}/*/${split(" ", local.routes[each.key].route_key)[0]}/documents/*"
}
