output "queue_arn" {
  description = "ARN of the upload events queue"
  value       = aws_sqs_queue.upload_events.arn
}

output "queue_url" {
  description = "URL of the upload events queue"
  value       = aws_sqs_queue.upload_events.id
}

output "queue_name" {
  description = "Name of the upload events queue"
  value       = aws_sqs_queue.upload_events.name
}

output "dlq_arn" {
  description = "ARN of the dead-letter queue"
  value       = aws_sqs_queue.dlq.arn
}

output "dlq_url" {
  description = "URL of the dead-letter queue"
  value       = aws_sqs_queue.dlq.id
}

output "dlq_alarm_name" {
  description = "Name of the CloudWatch alarm on the dead-letter queue"
  value       = aws_cloudwatch_metric_alarm.dlq_not_empty.alarm_name
}

output "alarm_arns" {
  description = "ARNs of the CloudWatch alarms created by this module"
  value       = [aws_cloudwatch_metric_alarm.dlq_not_empty.arn]
}

output "dlq_name" {
  description = "Name of the dead-letter queue"
  value       = aws_sqs_queue.dlq.name
}
