data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  common_tags = {
    Project   = var.project_name
    UseCase   = "UC08"
    ManagedBy = "Terraform"
  }
}

resource "aws_codestarconnections_connection" "github" {
  count         = var.existing_codestar_connection_arn == "" ? 1 : 0
  name          = "${var.project_name}-github"
  provider_type = "GitHub"
  tags          = local.common_tags
}

locals {
  codestar_connection_arn = (
    var.existing_codestar_connection_arn != ""
    ? var.existing_codestar_connection_arn
    : aws_codestarconnections_connection.github[0].arn
  )
}

module "kms" {
  source       = "./modules/kms"
  project_name = var.project_name
  aws_region   = var.aws_region
  account_id   = local.account_id
  tags         = local.common_tags
}

module "s3" {
  source       = "./modules/s3"
  project_name = var.project_name
  account_id   = local.account_id
  kms_key_arn  = module.kms.key_arn
  tags         = local.common_tags
}

module "ecr" {
  source           = "./modules/ecr"
  project_name     = var.project_name
  kms_key_arn      = module.kms.key_arn
  enable_inspector = var.enable_inspector
  account_id       = local.account_id
  tags             = local.common_tags
}

module "secrets_manager" {
  source                 = "./modules/secrets-manager"
  project_name           = var.project_name
  kms_key_arn            = module.kms.key_arn
  db_host                = var.db_host
  db_name                = var.db_name
  db_username            = var.db_username
  enable_secret_rotation = var.enable_secret_rotation
  tags                   = local.common_tags
}

module "iam" {
  source                  = "./modules/iam"
  project_name            = var.project_name
  aws_region              = var.aws_region
  account_id              = local.account_id
  kms_key_arn             = module.kms.key_arn
  artifacts_bucket_arn    = module.s3.artifacts_bucket_arn
  reports_bucket_arn      = module.s3.reports_bucket_arn
  ecr_repository_arn      = module.ecr.repository_arn
  db_secret_arn           = module.secrets_manager.secret_arn
  codestar_connection_arn = local.codestar_connection_arn
  tags                    = local.common_tags
}

module "ecs" {
  source                      = "./modules/ecs"
  project_name                = var.project_name
  aws_region                  = var.aws_region
  kms_key_arn                 = module.kms.key_arn
  ecr_repository_url          = module.ecr.repository_url
  db_secret_arn               = module.secrets_manager.secret_arn
  ecs_task_execution_role_arn = module.iam.ecs_task_execution_role_arn
  ecs_task_role_arn           = module.iam.ecs_task_role_arn
  ecs_desired_count           = var.ecs_desired_count
  tags                        = local.common_tags
}

module "codepipeline" {
  source                           = "./modules/codepipeline"
  project_name                     = var.project_name
  aws_region                       = var.aws_region
  account_id                       = local.account_id
  kms_key_arn                      = module.kms.key_arn
  artifacts_bucket_name            = module.s3.artifacts_bucket_name
  reports_bucket_name              = module.s3.reports_bucket_name
  github_repo                      = var.github_repo
  github_branch                    = var.github_branch
  codestar_connection_arn          = local.codestar_connection_arn
  ecr_repository_url               = module.ecr.repository_url
  ecr_repository_name              = module.ecr.repository_name
  ecs_cluster_name                 = module.ecs.cluster_name
  ecs_service_name                 = module.ecs.service_name
  container_name                   = module.ecs.container_name
  codepipeline_role_arn            = module.iam.codepipeline_role_arn
  codebuild_security_scan_role_arn = module.iam.codebuild_security_scan_role_arn
  codebuild_build_role_arn         = module.iam.codebuild_build_role_arn
  codebuild_inspector_role_arn     = module.iam.codebuild_inspector_role_arn
  codebuild_deploy_role_arn        = module.iam.codebuild_deploy_role_arn
  alert_email                      = var.alert_email
  tags                             = local.common_tags
}
