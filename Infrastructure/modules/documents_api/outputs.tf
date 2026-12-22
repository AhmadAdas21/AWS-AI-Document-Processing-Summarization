output "function_names" {
  description = "Lambda function name per route"
  value       = { for name, fn in aws_lambda_function.route : name => fn.function_name }
}

output "route_keys" {
  description = "Route keys added to the API"
  value       = [for route in aws_apigatewayv2_route.route : route.route_key]
}
