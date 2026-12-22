variable "layer_name" {
  description = "Name of the Lambda layer"
  type        = string
}

variable "description" {
  description = "Description of the Lambda layer"
  type        = string
  default     = "Third-party Python dependencies"
}

variable "source_dir" {
  description = "Built layer directory (contains python/)"
  type        = string
}

variable "package_output_path" {
  description = "Where to write the layer zip"
  type        = string
}
