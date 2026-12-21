# Phase 4: Step Functions workflow that processes one document.
#
#   MarkProcessing -> ExtractText -> Summarize -> MarkCompleted -> NotifyCompleted
#          \______________\______________\
#                                         -> MarkFailed -> NotifyFailed -> Fail
#
# Input:  {"document_id": "<uuid>"}
# Status transitions (PROCESSING / COMPLETED / FAILED) are written by the
# workflow itself through the DynamoDB integration; the Lambdas only produce
# data (extracted text, summary).

data "aws_kms_alias" "sns" {
  name = "alias/aws/sns"
}

locals {
  state_machine_name = "${var.name_prefix}-document-processing"

  lambda_transient_errors = [
    "Lambda.ServiceException",
    "Lambda.AWSLambdaException",
    "Lambda.SdkClientException",
    "Lambda.TooManyRequestsException",
  ]

  lambda_retry = [
    {
      ErrorEquals     = local.lambda_transient_errors
      IntervalSeconds = 2
      MaxAttempts     = 6
      BackoffRate     = 2
      JitterStrategy  = "FULL"
    },
    {
      # A handler raises an exception class named RetryableError for
      # temporary failures (e.g. model throttling) to be retried here.
      ErrorEquals     = ["RetryableError"]
      IntervalSeconds = 10
      MaxAttempts     = 3
      BackoffRate     = 2
      JitterStrategy  = "FULL"
    },
  ]

  dynamodb_retry = [
    {
      ErrorEquals     = ["DynamoDB.ProvisionedThroughputExceededException", "DynamoDB.ThrottlingException", "DynamoDB.InternalServerErrorException"]
      IntervalSeconds = 1
      MaxAttempts     = 5
      BackoffRate     = 2
      JitterStrategy  = "FULL"
    },
  ]

  catch_all = [
    {
      ErrorEquals = ["States.ALL"]
      ResultPath  = "$.error"
      Next        = "MarkFailed"
    },
  ]

  document_key = {
    document_id = { "S.$" = "$.document_id" }
  }

  definition = {
    Comment        = "Extracts and summarizes one uploaded document"
    StartAt        = "MarkProcessing"
    TimeoutSeconds = var.workflow_timeout_seconds
    States = {
      MarkProcessing = {
        Type     = "Task"
        Resource = "arn:aws:states:::dynamodb:updateItem"
        Parameters = {
          TableName                = var.documents_table_name
          Key                      = local.document_key
          ConditionExpression      = "attribute_exists(document_id)"
          UpdateExpression         = "SET #status = :status, #updated_at = :now, #execution_arn = :execution ADD #attempts :one"
          ExpressionAttributeNames = { "#status" = "status", "#updated_at" = "updated_at", "#execution_arn" = "execution_arn", "#attempts" = "processing_attempts" }
          ExpressionAttributeValues = {
            ":status"    = { S = "PROCESSING" }
            ":now"       = { "S.$" = "$$.State.EnteredTime" }
            ":execution" = { "S.$" = "$$.Execution.Id" }
            ":one"       = { N = "1" }
          }
        }
        ResultPath = null
        Retry      = local.dynamodb_retry
        Catch      = local.catch_all
        Next       = "ExtractText"
      }

      ExtractText = {
        Type           = "Task"
        Resource       = "arn:aws:states:::lambda:invoke"
        TimeoutSeconds = var.extract_timeout_seconds + 30
        Parameters = {
          FunctionName = var.extract_function_arn
          Payload = {
            "document_id.$"  = "$.document_id"
            "execution_id.$" = "$$.Execution.Id"
          }
        }
        ResultSelector = { "result.$" = "$.Payload" }
        ResultPath     = "$.extract"
        Retry          = local.lambda_retry
        Catch          = local.catch_all
        Next           = "Summarize"
      }

      Summarize = {
        Type           = "Task"
        Resource       = "arn:aws:states:::lambda:invoke"
        TimeoutSeconds = var.summarize_timeout_seconds + 30
        Parameters = {
          FunctionName = var.summarize_function_arn
          Payload = {
            "document_id.$"  = "$.document_id"
            "execution_id.$" = "$$.Execution.Id"
            "extract.$"      = "$.extract.result"
          }
        }
        ResultSelector = { "result.$" = "$.Payload" }
        ResultPath     = "$.summarize"
        Retry          = local.lambda_retry
        Catch          = local.catch_all
        Next           = "MarkCompleted"
      }

      MarkCompleted = {
        Type     = "Task"
        Resource = "arn:aws:states:::dynamodb:updateItem"
        Parameters = {
          TableName                = var.documents_table_name
          Key                      = local.document_key
          ConditionExpression      = "attribute_exists(document_id)"
          UpdateExpression         = "SET #status = :status, #updated_at = :now, #completed_at = :now REMOVE #error, #error_details"
          ExpressionAttributeNames = { "#status" = "status", "#updated_at" = "updated_at", "#completed_at" = "completed_at", "#error" = "error", "#error_details" = "error_details" }
          ExpressionAttributeValues = {
            ":status" = { S = "COMPLETED" }
            ":now"    = { "S.$" = "$$.State.EnteredTime" }
          }
        }
        ResultPath = null
        Retry      = local.dynamodb_retry
        Catch      = local.catch_all
        Next       = "NotifyCompleted"
      }

      NotifyCompleted = {
        Type     = "Task"
        Resource = "arn:aws:states:::sns:publish"
        Parameters = {
          TopicArn    = aws_sns_topic.document_events.arn
          "Message.$" = "States.Format('\\{\"document_id\":\"{}\",\"status\":\"COMPLETED\"\\}', $.document_id)"
          MessageAttributes = {
            status = { DataType = "String", StringValue = "COMPLETED" }
          }
        }
        ResultPath = null
        Retry = [
          { ErrorEquals = ["States.ALL"], IntervalSeconds = 2, MaxAttempts = 3, BackoffRate = 2 },
        ]
        # The document is already COMPLETED; a lost notification must not fail it.
        Catch = [
          { ErrorEquals = ["States.ALL"], ResultPath = "$.notification_error", Next = "CompletedWithoutNotification" },
        ]
        End = true
      }

      CompletedWithoutNotification = {
        Type = "Succeed"
      }

      MarkFailed = {
        Type     = "Task"
        Resource = "arn:aws:states:::dynamodb:updateItem"
        Parameters = {
          TableName                = var.documents_table_name
          Key                      = local.document_key
          ConditionExpression      = "attribute_exists(document_id)"
          UpdateExpression         = "SET #status = :status, #updated_at = :now, #error = :error, #error_details = :details"
          ExpressionAttributeNames = { "#status" = "status", "#updated_at" = "updated_at", "#error" = "error", "#error_details" = "error_details" }
          ExpressionAttributeValues = {
            ":status"  = { S = "FAILED" }
            ":now"     = { "S.$" = "$$.State.EnteredTime" }
            ":error"   = { "S.$" = "$.error.Error" }
            ":details" = { "S.$" = "States.JsonToString($.error)" }
          }
        }
        ResultPath = null
        Retry      = local.dynamodb_retry
        Next       = "NotifyFailed"
      }

      NotifyFailed = {
        Type     = "Task"
        Resource = "arn:aws:states:::sns:publish"
        Parameters = {
          TopicArn    = aws_sns_topic.document_events.arn
          "Message.$" = "States.Format('\\{\"document_id\":\"{}\",\"status\":\"FAILED\",\"error\":\"{}\"\\}', $.document_id, $.error.Error)"
          MessageAttributes = {
            status = { DataType = "String", StringValue = "FAILED" }
          }
        }
        ResultPath = null
        Retry = [
          { ErrorEquals = ["States.ALL"], IntervalSeconds = 2, MaxAttempts = 3, BackoffRate = 2 },
        ]
        Catch = [
          { ErrorEquals = ["States.ALL"], ResultPath = "$.notification_error", Next = "DocumentFailed" },
        ]
        Next = "DocumentFailed"
      }

      DocumentFailed = {
        Type  = "Fail"
        Error = "DocumentProcessingFailed"
        Cause = "The document could not be processed; see the error attribute of its record"
      }
    }
  }
}

# ---------------------------------------------------------------------------
# Notifications: completion and failure events
# Subscribers can filter on the "status" message attribute.
# ---------------------------------------------------------------------------

resource "aws_sns_topic" "document_events" {
  name              = "${var.name_prefix}-document-events"
  kms_master_key_id = "alias/aws/sns"
}

resource "aws_sns_topic_subscription" "email" {
  for_each = toset(var.notification_emails)

  topic_arn = aws_sns_topic.document_events.arn
  protocol  = "email"
  endpoint  = each.value
}

# ---------------------------------------------------------------------------
# IAM role of the state machine
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "assume_states" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "state_machine" {
  name               = "${local.state_machine_name}-role"
  assume_role_policy = data.aws_iam_policy_document.assume_states.json
}

data "aws_iam_policy_document" "state_machine" {
  statement {
    sid     = "InvokeProcessingFunctions"
    actions = ["lambda:InvokeFunction"]
    resources = [
      var.extract_function_arn,
      "${var.extract_function_arn}:*",
      var.summarize_function_arn,
      "${var.summarize_function_arn}:*",
    ]
  }

  statement {
    sid       = "UpdateDocumentStatus"
    actions   = ["dynamodb:UpdateItem"]
    resources = [var.documents_table_arn]
  }

  statement {
    sid       = "PublishDocumentEvents"
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.document_events.arn]
  }

  # The topic is encrypted with the AWS managed key for SNS.
  statement {
    sid       = "UseSnsEncryptionKey"
    actions   = ["kms:GenerateDataKey*", "kms:Decrypt"]
    resources = [data.aws_kms_alias.sns.target_key_arn]
  }

  # Required by Step Functions to deliver execution logs to CloudWatch Logs;
  # these actions do not support resource-level permissions.
  statement {
    sid = "DeliverExecutionLogs"
    actions = [
      "logs:CreateLogDelivery",
      "logs:GetLogDelivery",
      "logs:UpdateLogDelivery",
      "logs:DeleteLogDelivery",
      "logs:ListLogDeliveries",
      "logs:PutResourcePolicy",
      "logs:DescribeResourcePolicies",
      "logs:DescribeLogGroups",
    ]
    resources = ["*"]
  }

  # X-Ray actions do not support resource-level permissions.
  dynamic "statement" {
    for_each = var.enable_tracing ? [1] : []

    content {
      sid = "WriteTraces"
      actions = [
        "xray:PutTraceSegments",
        "xray:PutTelemetryRecords",
        "xray:GetSamplingRules",
        "xray:GetSamplingTargets",
      ]
      resources = ["*"]
    }
  }
}

resource "aws_iam_role_policy" "state_machine" {
  name   = "${local.state_machine_name}-policy"
  role   = aws_iam_role.state_machine.id
  policy = data.aws_iam_policy_document.state_machine.json
}

# ---------------------------------------------------------------------------
# State machine
# ---------------------------------------------------------------------------

# The /aws/vendedlogs/ prefix keeps the CloudWatch Logs resource policy small.
resource "aws_cloudwatch_log_group" "state_machine" {
  name              = "/aws/vendedlogs/states/${local.state_machine_name}"
  retention_in_days = var.log_retention_days
}

resource "aws_sfn_state_machine" "document_processing" {
  name       = local.state_machine_name
  type       = "STANDARD"
  role_arn   = aws_iam_role.state_machine.arn
  definition = jsonencode(local.definition)

  tracing_configuration {
    enabled = var.enable_tracing
  }

  logging_configuration {
    log_destination = "${aws_cloudwatch_log_group.state_machine.arn}:*"
    level           = "ERROR"
    # Execution input/output may contain document data; keep it out of the logs.
    include_execution_data = false
  }

  depends_on = [aws_iam_role_policy.state_machine]
}

# ---------------------------------------------------------------------------
# Alarms
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "executions" {
  for_each = {
    failed    = "ExecutionsFailed"
    timed-out = "ExecutionsTimedOut"
  }

  alarm_name          = "${local.state_machine_name}-executions-${each.key}"
  alarm_description   = "Document processing executions ${each.key}"
  namespace           = "AWS/States"
  metric_name         = each.value
  dimensions          = { StateMachineArn = aws_sfn_state_machine.document_processing.arn }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = var.alarm_actions
  ok_actions          = var.alarm_actions
}
