variable "project_name" {
  type = string
}

variable "kms_key_arn" {
  type = string
}

variable "enable_inspector" {
  type        = bool
  default     = true
  description = "Enable Amazon Inspector v2 ECR enhanced scanning"
}

variable "account_id" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
