# Job metadata, processing status and (later) summaries, keyed by document_id.

resource "aws_dynamodb_table" "documents" {
  name                        = "${var.name_prefix}-documents"
  billing_mode                = "PAY_PER_REQUEST"
  hash_key                    = "document_id"
  deletion_protection_enabled = var.deletion_protection

  attribute {
    name = "document_id"
    type = "S"
  }

  point_in_time_recovery {
    enabled = var.point_in_time_recovery
  }

  # Encryption at rest is always on; without a server_side_encryption block
  # DynamoDB uses an AWS owned key, which has no KMS cost.
}
