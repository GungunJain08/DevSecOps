variable "project_name" {
  type        = string
  default     = "uc08-devsecops"
  description = "Lowercase prefix for all AWS resources (must be globally unique with account ID for S3)"
}

variable "aws_region" {
  type        = string
  default     = "us-east-1"
  description = "AWS region to deploy the DevSecOps pipeline"
}

variable "github_repo" {
  type        = string
  description = "GitHub repository in owner/repo format (e.g., your-username/uc08-devsecops-pipeline)"
}

variable "github_branch" {
  type        = string
  default     = "main"
  description = "GitHub branch tracked by CodePipeline"
}

variable "existing_codestar_connection_arn" {
  type        = string
  default     = ""
  description = "Optional existing CodeStar/CodeConnections GitHub ARN; leave empty to create a new connection"
}

variable "enable_inspector" {
  type        = bool
  default     = true
  description = "Enable Amazon Inspector v2 ECR enhanced scanning"
}

variable "enable_secret_rotation" {
  type        = bool
  default     = true
  description = "Deploy lightweight Lambda rotator for 30-day automatic Secrets Manager rotation"
}

variable "ecs_desired_count" {
  type        = number
  default     = 0
  description = "Keep 0 on initial apply until first pipeline push to ECR; set to 1 during live demo"
}

variable "alert_email" {
  type        = string
  default     = ""
  description = "Optional email address to receive SNS alerts when security gates block a build"
}

variable "db_host" {
  type    = string
  default = "mysql.internal.local"
}

variable "db_name" {
  type    = string
  default = "devsecops_db"
}

variable "db_username" {
  type    = string
  default = "app_service_user"
}
