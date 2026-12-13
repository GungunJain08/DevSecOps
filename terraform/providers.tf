provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = var.project_name
      UseCase   = "UC08-DevSecOps"
      ManagedBy = "Terraform"
    }
  }
}
