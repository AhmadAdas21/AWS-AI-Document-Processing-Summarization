# Lambda layer with third-party Python dependencies.
# Build the directory first with scripts/build_lambda_layer.py; it must contain
# a top-level python/ folder, which Lambda adds to sys.path.

data "archive_file" "layer" {
  type        = "zip"
  source_dir  = var.source_dir
  output_path = var.package_output_path
}

resource "aws_lambda_layer_version" "this" {
  layer_name               = var.layer_name
  description              = var.description
  filename                 = data.archive_file.layer.output_path
  source_code_hash         = data.archive_file.layer.output_base64sha256
  compatible_runtimes      = ["python3.12"]
  compatible_architectures = ["arm64"]
}
