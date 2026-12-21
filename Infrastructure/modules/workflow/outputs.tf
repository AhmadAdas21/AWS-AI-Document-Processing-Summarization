output "state_machine_arn" {
  description = "ARN of the document processing state machine"
  value       = aws_sfn_state_machine.document_processing.arn
}

output "state_machine_name" {
  description = "Name of the document processing state machine"
  value       = aws_sfn_state_machine.document_processing.name
}

output "document_events_topic_arn" {
  description = "ARN of the SNS topic that receives completion and failure events"
  value       = aws_sns_topic.document_events.arn
}
