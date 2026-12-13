# Production Environment (Always-On HA)
aws_region             = "us-east-1"
project_name           = "uc08-devsecops-prod"
github_repo            = "GungunJain08/DevSecOps"
github_branch          = "main"
ecs_desired_count      = 2
enable_inspector       = true
enable_secret_rotation = true
alert_email            = "secops@example.com"
