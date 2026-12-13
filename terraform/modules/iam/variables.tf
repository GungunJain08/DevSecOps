variable "project_name" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "account_id" {
  type = string
}

variable "kms_key_arn" {
  type = string
}

variable "artifacts_bucket_arn" {
  type = string
}

variable "reports_bucket_arn" {
  type = string
}

variable "ecr_repository_arn" {
  type = string
}

variable "db_secret_arn" {
  type = string
}

variable "codestar_connection_arn" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
