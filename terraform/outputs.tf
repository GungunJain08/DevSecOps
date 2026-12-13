output "pipeline_name" {
  value       = module.codepipeline.pipeline_name
  description = "AWS CodePipeline name"
}

output "codestar_connection_arn" {
  value       = local.codestar_connection_arn
  description = "Authorize this GitHub connection in AWS Console -> Developer Tools -> Connections after terraform apply"
}

output "ecr_repository_url" {
  value       = module.ecr.repository_url
  description = "Amazon ECR repository URI"
}

output "kms_key_arn" {
  value       = module.kms.key_arn
  description = "Customer Managed KMS Key ARN"
}

output "secrets_manager_arn" {
  value       = module.secrets_manager.secret_arn
  description = "AWS Secrets Manager secret ARN for MySQL credentials"
}

output "artifacts_bucket" {
  value       = module.s3.artifacts_bucket_name
  description = "KMS-encrypted S3 bucket for CodePipeline artifacts"
}

output "reports_bucket" {
  value       = module.s3.reports_bucket_name
  description = "KMS-encrypted S3 bucket for Bandit, Gitleaks, npm audit, Trivy, and Inspector reports"
}

output "ecs_cluster_name" {
  value = module.ecs.cluster_name
}

output "ecs_service_name" {
  value = module.ecs.service_name
}

output "cloudwatch_dashboard" {
  value = module.codepipeline.cloudwatch_dashboard_name
}
