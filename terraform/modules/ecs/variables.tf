variable "project_name" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "kms_key_arn" {
  type = string
}

variable "ecr_repository_url" {
  type = string
}

variable "db_secret_arn" {
  type = string
}

variable "ecs_task_execution_role_arn" {
  type = string
}

variable "ecs_task_role_arn" {
  type = string
}

variable "ecs_desired_count" {
  type        = number
  default     = 0
  description = "Set to 0 initially (and when idle) to avoid ECR pull errors before first build and keep Fargate cost at $0. Set to 1 for live running demo."
}

variable "app_port" {
  type    = number
  default = 3000
}

variable "tags" {
  type    = map(string)
  default = {}
}
