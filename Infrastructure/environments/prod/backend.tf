terraform {
  # Partial configuration: the bucket name comes from backend.hcl
  # (copy backend.hcl.example and use the bootstrap output state_bucket_name).
  backend "s3" {
    key          = "prod/terraform.tfstate"
    region       = "eu-central-1"
    use_lockfile = true
    encrypt      = true
  }
}
