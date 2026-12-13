output "cluster_name" {
  value = aws_ecs_cluster.main.name
}

output "service_name" {
  value = aws_ecs_service.app.name
}

output "container_name" {
  value = "${var.project_name}-container"
}

output "ecs_log_group_name" {
  value = aws_cloudwatch_log_group.ecs.name
}
