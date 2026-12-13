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

variable "artifacts_bucket_name" {
  type = string
}

variable "reports_bucket_name" {
  type = string
}

variable "github_repo" {
  type        = string
  description = "GitHub repository in owner/repo format (e.g., username/uc08-devsecops)"
}

variable "github_branch" {
  type    = string
  default = "main"
}

variable "codestar_connection_arn" {
  type = string
}

variable "ecr_repository_url" {
  type = string
}

variable "ecr_repository_name" {
  type = string
}

variable "ecs_cluster_name" {
  type = string
}

variable "ecs_service_name" {
  type = string
}

variable "container_name" {
  type = string
}

variable "codepipeline_role_arn" {
  type = string
}

variable "codebuild_security_scan_role_arn" {
  type = string
}

variable "codebuild_build_role_arn" {
  type = string
}

variable "codebuild_inspector_role_arn" {
  type = string
}

variable "codebuild_deploy_role_arn" {
  type = string
}

variable "alert_email" {
  type    = string
  default = ""
}

variable "tags" {
  type    = map(string)
  default = {}
}
