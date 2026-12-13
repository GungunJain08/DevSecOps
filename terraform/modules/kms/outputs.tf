output "key_id" {
  value       = aws_kms_key.pipeline_cmk.key_id
  description = "KMS key ID"
}

output "key_arn" {
  value       = aws_kms_key.pipeline_cmk.arn
  description = "KMS key ARN"
}

output "key_alias" {
  value       = aws_kms_alias.pipeline_cmk.name
  description = "KMS key alias"
}
