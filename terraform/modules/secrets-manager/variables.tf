variable "project_name" {
  type = string
}

variable "kms_key_arn" {
  type = string
}

variable "db_host" {
  type    = string
  default = "mysql.internal.local"
}

variable "db_port" {
  type    = number
  default = 3306
}

variable "db_name" {
  type    = string
  default = "devsecops_db"
}

variable "db_username" {
  type    = string
  default = "app_service_user"
}

variable "enable_secret_rotation" {
  type        = bool
  default     = true
  description = "Deploy lightweight Lambda rotator and enable 30-day automatic secret rotation"
}

variable "rotation_days" {
  type    = number
  default = 30
}

variable "tags" {
  type    = map(string)
  default = {}
}
