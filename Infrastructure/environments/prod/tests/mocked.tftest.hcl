# Plans and applies this environment against a mocked AWS provider: no
# account or credentials needed. Run with: terraform init -backend=false && terraform test
#
# The processing layer stays off because it needs a built .build/processing_layer.

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
  mock_data "aws_kms_alias" {
    defaults = { target_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/example" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/example" }
  }
  mock_resource "aws_lambda_function" {
    defaults = {
      arn        = "arn:aws:lambda:eu-central-1:111122223333:function:example"
      invoke_arn = "arn:aws:apigateway:eu-central-1:lambda:path/2015-03-31/functions/example/invocations"
    }
  }
  mock_resource "aws_sqs_queue" {
    defaults = {
      arn = "arn:aws:sqs:eu-central-1:111122223333:example"
      id  = "https://sqs.eu-central-1.amazonaws.com/111122223333/example"
    }
  }
  mock_resource "aws_sfn_state_machine" {
    defaults = { arn = "arn:aws:states:eu-central-1:111122223333:stateMachine:example" }
  }
  mock_resource "aws_sns_topic" {
    defaults = { arn = "arn:aws:sns:eu-central-1:111122223333:example" }
  }
  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::example" }
  }
  mock_resource "aws_dynamodb_table" {
    defaults = { arn = "arn:aws:dynamodb:eu-central-1:111122223333:table/example" }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-central-1:111122223333:log-group:example" }
  }
  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-central-1:111122223333:alarm:example" }
  }
  mock_resource "aws_apigatewayv2_api" {
    defaults = {
      id            = "api123"
      execution_arn = "arn:aws:execute-api:eu-central-1:111122223333:api123"
    }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = strcontains(output.dashboard_url, "${var.project_name}-${var.environment}-overview")
    error_message = "The dashboard should be created by default."
  }

  assert {
    condition     = output.state_machine_arn == null && output.documents_api_functions == null
    error_message = "Phase 3 and 4 resources should be off by default."
  }
}

run "all_features" {
  command = apply

  variables {
    enable_upload_consumer     = true
    enable_document_processing = true
    enable_documents_api       = true
    api_authorization_type     = "JWT"
    notification_emails        = ["someone@example.com"]
    cors_allowed_origins       = ["https://example.com"]
  }

  assert {
    condition     = output.state_machine_arn != null && output.upload_consumer_function_name != null
    error_message = "The workflow and the upload consumer should exist."
  }

  assert {
    condition     = length(output.documents_api_functions) == 4
    error_message = "Each document route should have its own function."
  }

  assert {
    condition     = output.cognito_user_pool_id != null && output.cognito_client_id != null
    error_message = "JWT authorization should create the Cognito user pool and client."
  }
}

run "all_features_without_observability" {
  command = plan

  variables {
    enable_upload_consumer     = true
    enable_document_processing = true
    enable_documents_api       = true
    enable_tracing             = false
    enable_dashboard           = false
  }

  assert {
    condition     = output.dashboard_url == null
    error_message = "enable_dashboard = false should remove the dashboard."
  }
}
