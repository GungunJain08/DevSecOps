output "codepipeline_role_arn" {
  value = aws_iam_role.codepipeline.arn
}

output "codebuild_security_scan_role_arn" {
  value = aws_iam_role.codebuild_security_scan.arn
}

output "codebuild_build_role_arn" {
  value = aws_iam_role.codebuild_build.arn
}

output "codebuild_inspector_role_arn" {
  value = aws_iam_role.codebuild_inspector.arn
}

output "codebuild_deploy_role_arn" {
  value = aws_iam_role.codebuild_deploy.arn
}

output "ecs_task_execution_role_arn" {
  value = aws_iam_role.ecs_task_execution.arn
}

output "ecs_task_role_arn" {
  value = aws_iam_role.ecs_task.arn
}
