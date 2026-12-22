# Lets GitHub Actions sign in to AWS with short-lived OIDC tokens, so the
# repository stores no AWS keys.
#
# plan role   - read-only; used for pull-request plans and for the prod plan
#               that is reviewed before the prod deployment.
# deploy role - one per environment; only a job running in the GitHub
#               environment of the same name can assume it.

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  oidc_host  = "token.actions.githubusercontent.com"
  audience   = "sts.amazonaws.com"
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  repo_sub   = "repo:${var.github_repository}"

  provider_arn = (
    var.create_oidc_provider
    ? aws_iam_openid_connect_provider.github[0].arn
    : data.aws_iam_openid_connect_provider.github[0].arn
  )

  environments = toset(var.environments)
}

resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_oidc_provider ? 1 : 0

  url            = "https://${local.oidc_host}"
  client_id_list = [local.audience]
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.create_oidc_provider ? 0 : 1

  url = "https://${local.oidc_host}"
}

# ---------------------------------------------------------------------------
# Plan role (read-only)
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "plan_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = [local.audience]
    }

    # Pull requests from branches of this repository, and runs on the
    # deployment branch. Pull requests from forks get no OIDC token.
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values = [
        "${local.repo_sub}:pull_request",
        "${local.repo_sub}:ref:refs/heads/${var.deploy_branch}",
      ]
    }
  }
}

resource "aws_iam_role" "plan" {
  name                 = "${var.name_prefix}-github-plan"
  description          = "GitHub Actions: read-only Terraform plans for ${var.github_repository}"
  assume_role_policy   = data.aws_iam_policy_document.plan_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "plan_read_only" {
  role       = aws_iam_role.plan.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}

# ReadOnlyAccess can also read data. A plan only needs resource settings, so
# document contents, records, messages, logs and user details are denied.
data "aws_iam_policy_document" "plan_deny_data" {
  statement {
    sid    = "DenyObjectsOutsideTerraformState"
    effect = "Deny"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:GetObjectAttributes",
      "s3:GetObjectTorrent",
    ]
    not_resources = ["${var.state_bucket_arn}/*"]
  }

  statement {
    sid    = "DenyDataReads"
    effect = "Deny"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:BatchGetItem",
      "dynamodb:Query",
      "dynamodb:Scan",
      "dynamodb:PartiQLSelect",
      "dynamodb:GetRecords",
      "dynamodb:ExportTableToPointInTime",
      "sqs:ReceiveMessage",
      "logs:GetLogEvents",
      "logs:FilterLogEvents",
      "logs:StartQuery",
      "logs:GetQueryResults",
      "logs:StartLiveTail",
      "cognito-idp:ListUsers",
      "cognito-idp:ListUsersInGroup",
      "cognito-idp:AdminGetUser",
      "states:GetExecutionHistory",
      "states:DescribeExecution",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "plan_deny_data" {
  name   = "deny-data-reads"
  role   = aws_iam_role.plan.id
  policy = data.aws_iam_policy_document.plan_deny_data.json
}

# ---------------------------------------------------------------------------
# Deploy roles (one per environment)
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "deploy_trust" {
  for_each = local.environments

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = [local.audience]
    }

    # Only jobs that run in the GitHub environment of the same name. Restrict
    # that environment to the deployment branch (and add reviewers for prod)
    # in the repository settings.
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values   = ["${local.repo_sub}:environment:${each.key}"]
    }
  }
}

resource "aws_iam_role" "deploy" {
  for_each = local.environments

  name                 = "${var.name_prefix}-github-deploy-${each.key}"
  description          = "GitHub Actions: Terraform deployments of ${var.name_prefix}-${each.key}"
  assume_role_policy   = data.aws_iam_policy_document.deploy_trust[each.key].json
  max_session_duration = 3600
}

# Everything except IAM, Organizations and account settings.
resource "aws_iam_role_policy_attachment" "deploy_power_user" {
  for_each = local.environments

  role       = aws_iam_role.deploy[each.key].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/PowerUserAccess"
}

data "aws_iam_policy_document" "deploy" {
  for_each = local.environments

  # IAM only for the roles of this environment (named <prefix>-<env>-*).
  statement {
    sid = "ManageEnvironmentRoles"
    actions = [
      "iam:CreateRole",
      "iam:DeleteRole",
      "iam:GetRole",
      "iam:UpdateRole",
      "iam:UpdateRoleDescription",
      "iam:UpdateAssumeRolePolicy",
      "iam:TagRole",
      "iam:UntagRole",
      "iam:ListRoleTags",
      "iam:PutRolePolicy",
      "iam:GetRolePolicy",
      "iam:DeleteRolePolicy",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies",
      "iam:ListInstanceProfilesForRole",
    ]
    resources = ["arn:${local.partition}:iam::${local.account_id}:role/${var.name_prefix}-${each.key}-*"]
  }

  statement {
    sid       = "PassEnvironmentRoles"
    actions   = ["iam:PassRole"]
    resources = ["arn:${local.partition}:iam::${local.account_id}:role/${var.name_prefix}-${each.key}-*"]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["lambda.amazonaws.com", "states.amazonaws.com"]
    }
  }

  # The state bucket keeps its settings and every state version, so a bad
  # run can always be rolled back.
  statement {
    sid    = "ProtectStateBucket"
    effect = "Deny"
    actions = [
      "s3:DeleteBucket",
      "s3:PutBucketPolicy",
      "s3:DeleteBucketPolicy",
      "s3:PutBucketVersioning",
      "s3:PutLifecycleConfiguration",
      "s3:PutBucketPublicAccessBlock",
      "s3:PutEncryptionConfiguration",
      "s3:DeleteObjectVersion",
    ]
    resources = [var.state_bucket_arn, "${var.state_bucket_arn}/*"]
  }

  # Guardrail: the other environments' state and named resources are off
  # limits. API Gateway and Cognito have generated IDs, so they are not
  # covered; use separate AWS accounts for full isolation.
  dynamic "statement" {
    for_each = length(setsubtract(local.environments, [each.key])) > 0 ? [1] : []

    content {
      sid       = "DenyOtherEnvironments"
      effect    = "Deny"
      actions   = ["*"]
      resources = flatten([for other in setsubtract(local.environments, [each.key]) : local.environment_arns[other]])
    }
  }
}

locals {
  environment_arns = {
    for env in var.environments : env => [
      "${var.state_bucket_arn}/${env}/*",
      "arn:${local.partition}:s3:::${var.name_prefix}-${env}-*",
      "arn:${local.partition}:dynamodb:*:${local.account_id}:table/${var.name_prefix}-${env}-*",
      "arn:${local.partition}:lambda:*:${local.account_id}:function:${var.name_prefix}-${env}-*",
      "arn:${local.partition}:lambda:*:${local.account_id}:layer:${var.name_prefix}-${env}-*",
      "arn:${local.partition}:sqs:*:${local.account_id}:${var.name_prefix}-${env}-*",
      "arn:${local.partition}:sns:*:${local.account_id}:${var.name_prefix}-${env}-*",
      "arn:${local.partition}:states:*:${local.account_id}:stateMachine:${var.name_prefix}-${env}-*",
      "arn:${local.partition}:states:*:${local.account_id}:execution:${var.name_prefix}-${env}-*",
      "arn:${local.partition}:logs:*:${local.account_id}:log-group:/aws/lambda/${var.name_prefix}-${env}-*",
      "arn:${local.partition}:logs:*:${local.account_id}:log-group:/aws/apigateway/${var.name_prefix}-${env}-*",
      "arn:${local.partition}:logs:*:${local.account_id}:log-group:/aws/vendedlogs/states/${var.name_prefix}-${env}-*",
      "arn:${local.partition}:cloudwatch:*:${local.account_id}:alarm:${var.name_prefix}-${env}-*",
      "arn:${local.partition}:cloudwatch::${local.account_id}:dashboard/${var.name_prefix}-${env}-*",
      "arn:${local.partition}:iam::${local.account_id}:role/${var.name_prefix}-${env}-*",
    ]
  }
}

resource "aws_iam_role_policy" "deploy" {
  for_each = local.environments

  name   = "terraform-deploy"
  role   = aws_iam_role.deploy[each.key].id
  policy = data.aws_iam_policy_document.deploy[each.key].json
}
