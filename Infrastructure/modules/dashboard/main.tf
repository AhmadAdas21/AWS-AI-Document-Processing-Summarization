# CloudWatch dashboard for the whole pipeline, laid out in the order a document
# travels: API -> queue -> workflow -> Lambda functions -> DynamoDB -> errors.
# Rows for parts that are not deployed yet are left out.

data "aws_region" "current" {}

locals {
  region         = data.aws_region.current.region
  dashboard_name = "${var.name_prefix}-overview"
  console_url    = "https://${local.region}.console.aws.amazon.com/cloudwatch/home?region=${local.region}"

  # Series colors, readable on both the light and dark console themes. Each
  # function keeps its color in every chart. Status colors mean state only.
  blue    = "#338ced"
  orange  = "#e76624"
  aqua    = "#00a888"
  yellow  = "#d28e05"
  magenta = "#e24d8b"

  good     = "#0aac23"
  serious  = "#f18a59"
  critical = "#dc3c3d"

  api_function_colors = {
    upload-url      = local.blue
    get-document    = local.orange
    get-summary     = local.aqua
    retry-document  = local.yellow
    delete-document = local.magenta
  }
  pipeline_function_colors = {
    upload-consumer = local.blue
    extract-text    = local.orange
    summarize       = local.aqua
  }

  has_workflow = var.state_machine_arn != null

  # Shared chart settings: one zero-based axis per chart.
  chart = {
    view    = "timeSeries"
    stacked = false
    region  = local.region
    period  = 300
  }
  number = {
    view                 = "singleValue"
    region               = local.region
    setPeriodToTimeRange = true # total for the selected time range
    sparkline            = false
  }
  count_axis = { left = { min = 0, label = "Count", showUnits = false } }
  ms_axis    = { left = { min = 0, label = "Milliseconds", showUnits = false } }
  s_axis     = { left = { min = 0, label = "Seconds", showUnits = false } }

  # -------------------------------------------------------------------------
  # Lambda rows: invocations, errors, duration, for one group of functions
  # -------------------------------------------------------------------------

  api_functions      = { for k, v in local.api_function_colors : k => { name = var.api_functions[k], color = v } if contains(keys(var.api_functions), k) }
  pipeline_functions = { for k, v in local.pipeline_function_colors : k => { name = var.pipeline_functions[k], color = v } if contains(keys(var.pipeline_functions), k) }

  lambda_rows = [
    for group in [
      { title = "API functions", functions = local.api_functions },
      { title = "Pipeline functions", functions = local.pipeline_functions },
      ] : {
      enabled = length(group.functions) > 0
      height  = 6
      widgets = [
        {
          x = 0, width = 8, type = "metric"
          properties = merge(local.chart, {
            title   = "${group.title}: invocations"
            stat    = "Sum"
            yAxis   = local.count_axis
            metrics = [for label, fn in group.functions : ["AWS/Lambda", "Invocations", "FunctionName", fn.name, { label = label, color = fn.color }]]
          })
        },
        {
          x = 8, width = 8, type = "metric"
          properties = merge(local.chart, {
            title = "${group.title}: errors and throttles"
            stat  = "Sum"
            yAxis = local.count_axis
            metrics = concat(
              [for label, fn in group.functions : ["AWS/Lambda", "Errors", "FunctionName", fn.name, { label = "${label} errors", color = fn.color }]],
              # Account-level concurrency problems hit every function alike, so throttles are one total.
              [[{ expression = "SUM([${join(",", [for i, label in keys(group.functions) : "t${i}"])}])", label = "All throttles", color = local.critical }]],
              [for i, label in keys(group.functions) : ["AWS/Lambda", "Throttles", "FunctionName", group.functions[label].name, { id = "t${i}", visible = false }]],
            )
          })
        },
        {
          x = 16, width = 8, type = "metric"
          properties = merge(local.chart, {
            title   = "${group.title}: duration, p95"
            stat    = "p95"
            yAxis   = local.ms_axis
            metrics = [for label, fn in group.functions : ["AWS/Lambda", "Duration", "FunctionName", fn.name, { label = label, color = fn.color }]]
          })
        },
      ]
    }
  ]

  # -------------------------------------------------------------------------
  # Rows, top to bottom
  # -------------------------------------------------------------------------

  all_rows = concat(
    [
      {
        enabled = true
        height  = 2
        widgets = [
          {
            x = 0, width = 24, type = "text"
            properties = {
              markdown = "# ${local.dashboard_name}\n[X-Ray traces](${local.console_url}#xray:traces/query) | [Alarms](${local.console_url}#alarmsV2:) | [Log groups](${local.console_url}#logsV2:log-groups)"
            }
          },
        ]
      },
      {
        enabled = length(var.alarm_arns) > 0
        height  = 3
        widgets = [
          { x = 0, width = 24, type = "alarm", properties = { title = "Alarms", alarms = var.alarm_arns } },
        ]
      },
      # Headline numbers
      {
        enabled = true
        height  = 4
        widgets = [
          {
            x = 0, width = 8, type = "metric"
            properties = merge(local.number, {
              title = "API, selected time range"
              stat  = "Sum"
              metrics = [
                ["AWS/ApiGateway", "Count", "ApiId", var.api_id, { label = "Requests" }],
                ["AWS/ApiGateway", "5xx", "ApiId", var.api_id, { label = "Server errors (5xx)" }],
              ]
            })
          },
          {
            x = 8, width = 8, type = "metric"
            properties = merge(local.number, {
              title = "Upload events, selected time range"
              stat  = "Sum"
              metrics = [
                ["AWS/SQS", "NumberOfMessagesSent", "QueueName", var.queue_name, { label = "Received" }],
                ["AWS/SQS", "NumberOfMessagesDeleted", "QueueName", var.queue_name, { label = "Handled" }],
              ]
            })
          },
          {
            x = 16, width = 8, type = "metric"
            properties = merge(local.number, {
              title                = "Waiting now"
              stat                 = "Maximum"
              period               = 60
              setPeriodToTimeRange = false # latest value, not a total
              metrics = [
                ["AWS/SQS", "ApproximateNumberOfMessagesVisible", "QueueName", var.queue_name, { label = "In queue" }],
                ["AWS/SQS", "ApproximateNumberOfMessagesVisible", "QueueName", var.dlq_name, { label = "In dead-letter queue" }],
              ]
            })
          },
        ]
      },
      # API Gateway
      {
        enabled = true
        height  = 6
        widgets = [
          {
            x = 0, width = 8, type = "metric"
            properties = merge(local.chart, {
              title   = "API: requests"
              stat    = "Sum"
              yAxis   = local.count_axis
              metrics = [["AWS/ApiGateway", "Count", "ApiId", var.api_id, { label = "Requests", color = local.blue }]]
            })
          },
          {
            x = 8, width = 8, type = "metric"
            properties = merge(local.chart, {
              title = "API: errors"
              stat  = "Sum"
              yAxis = local.count_axis
              metrics = [
                ["AWS/ApiGateway", "4xx", "ApiId", var.api_id, { label = "Client errors (4xx)", color = local.serious }],
                ["AWS/ApiGateway", "5xx", "ApiId", var.api_id, { label = "Server errors (5xx)", color = local.critical }],
              ]
            })
          },
          {
            x = 16, width = 8, type = "metric"
            properties = merge(local.chart, {
              title = "API: latency"
              yAxis = local.ms_axis
              metrics = [
                ["AWS/ApiGateway", "Latency", "ApiId", var.api_id, { label = "p50", stat = "p50", color = local.blue }],
                ["AWS/ApiGateway", "Latency", "ApiId", var.api_id, { label = "p95", stat = "p95", color = local.orange }],
              ]
            })
          },
        ]
      },
      # SQS
      {
        enabled = true
        height  = 6
        widgets = [
          {
            x = 0, width = 8, type = "metric"
            properties = merge(local.chart, {
              title = "Upload queue: messages"
              stat  = "Maximum"
              yAxis = local.count_axis
              metrics = [
                ["AWS/SQS", "ApproximateNumberOfMessagesVisible", "QueueName", var.queue_name, { label = "Waiting", color = local.blue }],
                ["AWS/SQS", "ApproximateNumberOfMessagesNotVisible", "QueueName", var.queue_name, { label = "In flight", color = local.orange }],
              ]
            })
          },
          {
            x = 8, width = 8, type = "metric"
            properties = merge(local.chart, {
              title   = "Upload queue: age of oldest message"
              stat    = "Maximum"
              yAxis   = local.s_axis
              metrics = [["AWS/SQS", "ApproximateAgeOfOldestMessage", "QueueName", var.queue_name, { label = "Oldest message", color = local.blue }]]
            })
          },
          {
            x = 16, width = 8, type = "metric"
            properties = merge(local.chart, {
              title   = "Dead-letter queue: messages"
              stat    = "Maximum"
              yAxis   = local.count_axis
              metrics = [["AWS/SQS", "ApproximateNumberOfMessagesVisible", "QueueName", var.dlq_name, { label = "Failed events", color = local.critical }]]
            })
          },
        ]
      },
      # Step Functions
      {
        enabled = local.has_workflow
        height  = 6
        widgets = [
          {
            x = 0, width = 8, type = "metric"
            properties = merge(local.number, {
              title = "Documents, selected time range"
              stat  = "Sum"
              metrics = [
                ["AWS/States", "ExecutionsSucceeded", "StateMachineArn", var.state_machine_arn, { label = "Completed" }],
                ["AWS/States", "ExecutionsFailed", "StateMachineArn", var.state_machine_arn, { label = "Failed" }],
              ]
            })
          },
          {
            x = 8, width = 8, type = "metric"
            properties = merge(local.chart, {
              title = "Workflow: results"
              stat  = "Sum"
              yAxis = local.count_axis
              metrics = [
                ["AWS/States", "ExecutionsSucceeded", "StateMachineArn", var.state_machine_arn, { label = "Completed", color = local.good }],
                ["AWS/States", "ExecutionsFailed", "StateMachineArn", var.state_machine_arn, { label = "Failed", color = local.critical }],
                ["AWS/States", "ExecutionsTimedOut", "StateMachineArn", var.state_machine_arn, { label = "Timed out", color = local.serious }],
              ]
            })
          },
          {
            x = 16, width = 8, type = "metric"
            properties = merge(local.chart, {
              title = "Workflow: time to process a document"
              yAxis = local.s_axis
              metrics = [
                [{ expression = "p50ms/1000", label = "p50", color = local.blue }],
                [{ expression = "p95ms/1000", label = "p95", color = local.orange }],
                ["AWS/States", "ExecutionTime", "StateMachineArn", var.state_machine_arn, { id = "p50ms", stat = "p50", visible = false }],
                ["AWS/States", "ExecutionTime", "StateMachineArn", var.state_machine_arn, { id = "p95ms", stat = "p95", visible = false }],
              ]
            })
          },
        ]
      },
    ],
    local.lambda_rows,
    [
      # DynamoDB
      {
        enabled = true
        height  = 6
        widgets = [
          {
            x = 0, width = 12, type = "metric"
            properties = merge(local.chart, {
              title = "DynamoDB: consumed capacity"
              stat  = "Sum"
              yAxis = { left = { min = 0, label = "Capacity units", showUnits = false } }
              metrics = [
                ["AWS/DynamoDB", "ConsumedReadCapacityUnits", "TableName", var.table_name, { label = "Read", color = local.blue }],
                ["AWS/DynamoDB", "ConsumedWriteCapacityUnits", "TableName", var.table_name, { label = "Write", color = local.orange }],
              ]
            })
          },
          {
            x = 12, width = 12, type = "metric"
            properties = merge(local.chart, {
              title = "DynamoDB: throttled requests"
              stat  = "Sum"
              yAxis = local.count_axis
              metrics = [
                ["AWS/DynamoDB", "ReadThrottleEvents", "TableName", var.table_name, { label = "Read", color = local.blue }],
                ["AWS/DynamoDB", "WriteThrottleEvents", "TableName", var.table_name, { label = "Write", color = local.orange }],
              ]
            })
          },
        ]
      },
      # Latest errors from every function's JSON logs
      {
        enabled = true
        height  = 7
        widgets = [
          {
            x = 0, width = 24, type = "log"
            properties = {
              title  = "Latest errors in the function logs"
              region = local.region
              view   = "table"
              query = join(" | ", concat(
                [for name in concat(values(var.api_functions), values(var.pipeline_functions)) : "SOURCE '/aws/lambda/${name}'"],
                [
                  "fields @timestamp, @log, document_id, coalesce(message, errorMessage) as error, coalesce(request_id, requestId) as request",
                  "filter level in ['ERROR', 'CRITICAL'] or ispresent(errorType)",
                  "sort @timestamp desc",
                  "limit 20",
                ],
              ))
            }
          },
        ]
      },
    ],
  )

  rows = [for row in local.all_rows : row if row.enabled]

  # Each row starts where the previous ones end.
  widgets = flatten([
    for i, row in local.rows : [
      for widget in row.widgets : merge(widget, {
        y      = sum(concat([0], [for previous in slice(local.rows, 0, i) : previous.height]))
        height = row.height
      })
    ]
  ])
}

resource "aws_cloudwatch_dashboard" "this" {
  dashboard_name = local.dashboard_name
  dashboard_body = jsonencode({
    start          = "-PT24H"
    periodOverride = "inherit"
    widgets        = local.widgets
  })
}
