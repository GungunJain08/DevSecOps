# CloudWatch Log Groups for CodeBuild stages (encrypted with CMK)
resource "aws_cloudwatch_log_group" "security_scan" {
  name              = "/aws/codebuild/${var.project_name}-security-scan"
  retention_in_days = 7
  kms_key_id        = var.kms_key_arn
  tags              = var.tags
}

resource "aws_cloudwatch_log_group" "build" {
  name              = "/aws/codebuild/${var.project_name}-build"
  retention_in_days = 7
  kms_key_id        = var.kms_key_arn
  tags              = var.tags
}

resource "aws_cloudwatch_log_group" "inspector_gate" {
  name              = "/aws/codebuild/${var.project_name}-inspector-gate"
  retention_in_days = 7
  kms_key_id        = var.kms_key_arn
  tags              = var.tags
}

resource "aws_cloudwatch_log_group" "deploy" {
  name              = "/aws/codebuild/${var.project_name}-deploy"
  retention_in_days = 7
  kms_key_id        = var.kms_key_arn
  tags              = var.tags
}

# CodeBuild Stage 1: Security Scan (Gitleaks + Bandit + npm audit)
resource "aws_codebuild_project" "security_scan" {
  name           = "${var.project_name}-security-scan"
  description    = "SAST (Bandit), SCA (npm audit), and Secret Detection (Gitleaks)"
  service_role   = var.codebuild_security_scan_role_arn
  encryption_key = var.kms_key_arn
  build_timeout  = 15

  artifacts {
    type = "CODEPIPELINE"
  }

  environment {
    compute_type    = "BUILD_GENERAL1_SMALL"
    image           = "aws/codebuild/standard:7.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = false

    environment_variable {
      name  = "REPORTS_BUCKET"
      value = var.reports_bucket_name
    }
    environment_variable {
      name  = "KMS_KEY_ARN"
      value = var.kms_key_arn
    }
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = "buildspec/security-scan.yml"
  }

  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.security_scan.name
    }
  }

  tags = var.tags
}

# CodeBuild Stage 2: Docker Build + Trivy Container Scan + ECR Push
resource "aws_codebuild_project" "build" {
  name           = "${var.project_name}-build"
  description    = "Build Docker image, enforce Trivy container gate, push clean image to ECR"
  service_role   = var.codebuild_build_role_arn
  encryption_key = var.kms_key_arn
  build_timeout  = 20

  artifacts {
    type = "CODEPIPELINE"
  }

  environment {
    compute_type    = "BUILD_GENERAL1_SMALL"
    image           = "aws/codebuild/standard:7.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = true

    environment_variable {
      name  = "AWS_ACCOUNT_ID"
      value = var.account_id
    }
    environment_variable {
      name  = "ECR_REPOSITORY_URI"
      value = var.ecr_repository_url
    }
    environment_variable {
      name  = "ECR_REPOSITORY_NAME"
      value = var.ecr_repository_name
    }
    environment_variable {
      name  = "CONTAINER_NAME"
      value = var.container_name
    }
    environment_variable {
      name  = "REPORTS_BUCKET"
      value = var.reports_bucket_name
    }
    environment_variable {
      name  = "KMS_KEY_ARN"
      value = var.kms_key_arn
    }
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = "buildspec/build.yml"
  }

  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.build.name
    }
  }

  tags = var.tags
}

# CodeBuild Stage 3: Synchronous Amazon Inspector Deployment Gate
resource "aws_codebuild_project" "inspector_gate" {
  name           = "${var.project_name}-inspector-gate"
  description    = "Synchronous gate polling Amazon Inspector v2 ECR findings before deploy"
  service_role   = var.codebuild_inspector_role_arn
  encryption_key = var.kms_key_arn
  build_timeout  = 15

  artifacts {
    type = "CODEPIPELINE"
  }

  environment {
    compute_type    = "BUILD_GENERAL1_SMALL"
    image           = "aws/codebuild/standard:7.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = false

    environment_variable {
      name  = "REPORTS_BUCKET"
      value = var.reports_bucket_name
    }
    environment_variable {
      name  = "KMS_KEY_ARN"
      value = var.kms_key_arn
    }
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = "buildspec/inspector-gate.yml"
  }

  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.inspector_gate.name
    }
  }

  tags = var.tags
}

# CodeBuild Stage 4: Deploy Approved Image to ECS Fargate
resource "aws_codebuild_project" "deploy" {
  name           = "${var.project_name}-deploy"
  description    = "Deploy gate-approved image to ECS Fargate using Secrets Manager credentials"
  service_role   = var.codebuild_deploy_role_arn
  encryption_key = var.kms_key_arn
  build_timeout  = 15

  artifacts {
    type = "CODEPIPELINE"
  }

  environment {
    compute_type    = "BUILD_GENERAL1_SMALL"
    image           = "aws/codebuild/standard:7.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = false

    environment_variable {
      name  = "ECS_CLUSTER_NAME"
      value = var.ecs_cluster_name
    }
    environment_variable {
      name  = "ECS_SERVICE_NAME"
      value = var.ecs_service_name
    }
    environment_variable {
      name  = "CONTAINER_NAME"
      value = var.container_name
    }
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = "buildspec/deploy.yml"
  }

  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.deploy.name
    }
  }

  tags = var.tags
}

# AWS CodePipeline Orchestration
resource "aws_codepipeline" "devsecops" {
  name     = "${var.project_name}-pipeline"
  role_arn = var.codepipeline_role_arn

  artifact_store {
    location = var.artifacts_bucket_name
    type     = "S3"

    encryption_key {
      id   = var.kms_key_arn
      type = "KMS"
    }
  }

  stage {
    name = "Source"

    action {
      name             = "GitHub_Source"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeStarSourceConnection"
      version          = "1"
      output_artifacts = ["SourceOutput"]

      configuration = {
        ConnectionArn    = var.codestar_connection_arn
        FullRepositoryId = var.github_repo
        BranchName       = var.github_branch
        DetectChanges    = "true"
      }
    }
  }

  stage {
    name = "Security_Scan"

    action {
      name             = "SAST_SCA_Secrets_Scan"
      category         = "Test"
      owner            = "AWS"
      provider         = "CodeBuild"
      version          = "1"
      input_artifacts  = ["SourceOutput"]
      output_artifacts = ["SecurityScanOutput"]

      configuration = {
        ProjectName = aws_codebuild_project.security_scan.name
      }
    }
  }

  stage {
    name = "Build_And_Container_Scan"

    action {
      name             = "Docker_Build_And_Trivy_Gate"
      category         = "Build"
      owner            = "AWS"
      provider         = "CodeBuild"
      version          = "1"
      input_artifacts  = ["SourceOutput"]
      output_artifacts = ["BuildOutput"]

      configuration = {
        ProjectName = aws_codebuild_project.build.name
      }
    }
  }

  stage {
    name = "Inspector_Security_Gate"

    action {
      name             = "Amazon_Inspector_Gate"
      category         = "Test"
      owner            = "AWS"
      provider         = "CodeBuild"
      version          = "1"
      input_artifacts  = ["BuildOutput"]
      output_artifacts = ["InspectorOutput"]

      configuration = {
        ProjectName = aws_codebuild_project.inspector_gate.name
      }
    }
  }

  stage {
    name = "Deploy"

    action {
      name            = "Deploy_To_ECS_Fargate"
      category        = "Build"
      owner           = "AWS"
      provider        = "CodeBuild"
      version         = "1"
      input_artifacts = ["BuildOutput", "InspectorOutput"]

      configuration = {
        ProjectName   = aws_codebuild_project.deploy.name
        PrimarySource = "InspectorOutput"
      }
    }
  }

  tags = var.tags
}

# CloudWatch Monitoring, Metric Filters, SNS Alerts, and Dashboard
resource "aws_sns_topic" "security_alerts" {
  name              = "${var.project_name}-security-alerts"
  kms_master_key_id = var.kms_key_arn
  tags              = var.tags
}

resource "aws_sns_topic_subscription" "email" {
  count     = var.alert_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.security_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_log_metric_filter" "security_scan_blocked" {
  name           = "${var.project_name}-security-scan-blocked"
  pattern        = "BLOCKED"
  log_group_name = aws_cloudwatch_log_group.security_scan.name

  metric_transformation {
    name      = "SecurityGateBlockedCount"
    namespace = "${var.project_name}/DevSecOps"
    value     = "1"
  }
}

resource "aws_cloudwatch_log_metric_filter" "trivy_blocked" {
  name           = "${var.project_name}-trivy-blocked"
  pattern        = "BLOCKED"
  log_group_name = aws_cloudwatch_log_group.build.name

  metric_transformation {
    name      = "SecurityGateBlockedCount"
    namespace = "${var.project_name}/DevSecOps"
    value     = "1"
  }
}

resource "aws_cloudwatch_log_metric_filter" "inspector_blocked" {
  name           = "${var.project_name}-inspector-blocked"
  pattern        = "BLOCKED"
  log_group_name = aws_cloudwatch_log_group.inspector_gate.name

  metric_transformation {
    name      = "SecurityGateBlockedCount"
    namespace = "${var.project_name}/DevSecOps"
    value     = "1"
  }
}

resource "aws_cloudwatch_metric_alarm" "security_gate_blocked" {
  alarm_name          = "${var.project_name}-security-gate-blocked"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "SecurityGateBlockedCount"
  namespace           = "${var.project_name}/DevSecOps"
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  alarm_description   = "Triggers whenever Gitleaks, Bandit, npm audit, Trivy, or Amazon Inspector blocks a deployment."
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.security_alerts.arn]
  tags                = var.tags
}

resource "aws_cloudwatch_dashboard" "devsecops" {
  dashboard_name = "${var.project_name}-security-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          title   = "Security Gate Violations Blocked"
          region  = var.aws_region
          stat    = "Sum"
          period  = 300
          metrics = [["${var.project_name}/DevSecOps", "SecurityGateBlockedCount"]]
        }
      },
      {
        type   = "log"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "Recent Security Gate Evaluations"
          region = var.aws_region
          query  = "SOURCE '${aws_cloudwatch_log_group.security_scan.name}' | SOURCE '${aws_cloudwatch_log_group.build.name}' | SOURCE '${aws_cloudwatch_log_group.inspector_gate.name}' | fields @timestamp, @logStream, @message | filter @message like /BLOCKED|PASSED/ | sort @timestamp desc | limit 25"
        }
      }
    ]
  })
}
