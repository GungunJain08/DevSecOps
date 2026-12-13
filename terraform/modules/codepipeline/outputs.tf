output "pipeline_name" {
  value = aws_codepipeline.devsecops.name
}

output "pipeline_arn" {
  value = aws_codepipeline.devsecops.arn
}

output "sns_alerts_topic_arn" {
  value = aws_sns_topic.security_alerts.arn
}

output "cloudwatch_dashboard_name" {
  value = aws_cloudwatch_dashboard.devsecops.dashboard_name
}
