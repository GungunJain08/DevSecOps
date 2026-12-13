variable "project_name" {
  type        = string
  description = "Project prefix for KMS key alias and tags"
}

variable "aws_region" {
  type        = string
  description = "AWS region"
}

variable "account_id" {
  type        = string
  description = "AWS account ID"
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Common resource tags"
}
