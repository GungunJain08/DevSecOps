resource "random_password" "db_password" {
  length           = 24
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

resource "aws_secretsmanager_secret" "db_credentials" {
  name                    = "${var.project_name}/mysql/credentials"
  description             = "MySQL runtime credentials encrypted with customer-managed KMS key"
  kms_key_id              = var.kms_key_arn
  recovery_window_in_days = 0
  tags                    = merge(var.tags, { Name = "${var.project_name}-db-secret" })
}

resource "aws_secretsmanager_secret_version" "db_credentials" {
  secret_id = aws_secretsmanager_secret.db_credentials.id
  secret_string = jsonencode({
    host     = var.db_host
    port     = var.db_port
    dbname   = var.db_name
    username = var.db_username
    password = random_password.db_password.result
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}

data "archive_file" "rotation_lambda" {
  count       = var.enable_secret_rotation ? 1 : 0
  type        = "zip"
  source_file = "${path.module}/rotation_handler.py"
  output_path = "${path.module}/rotation_handler.zip"
}

resource "aws_iam_role" "rotation_lambda" {
  count = var.enable_secret_rotation ? 1 : 0
  name  = "${var.project_name}-secret-rotation-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "lambda.amazonaws.com" }
        Action    = "sts:AssumeRole"
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "rotation_lambda" {
  count = var.enable_secret_rotation ? 1 : 0
  name  = "${var.project_name}-secret-rotation-policy"
  role  = aws_iam_role.rotation_lambda[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:DescribeSecret",
          "secretsmanager:GetSecretValue",
          "secretsmanager:PutSecretValue",
          "secretsmanager:UpdateSecretVersionStage"
        ]
        Resource = aws_secretsmanager_secret.db_credentials.arn
      },
      {
        Effect   = "Allow"
        Action   = ["secretsmanager:GetRandomPassword"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:Encrypt",
          "kms:GenerateDataKey*"
        ]
        Resource = var.kms_key_arn
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:*:*:*"
      }
    ]
  })
}

resource "aws_lambda_function" "rotation" {
  count            = var.enable_secret_rotation ? 1 : 0
  function_name    = "${var.project_name}-db-secret-rotator"
  role             = aws_iam_role.rotation_lambda[0].arn
  handler          = "rotation_handler.lambda_handler"
  runtime          = "python3.12"
  filename         = data.archive_file.rotation_lambda[0].output_path
  source_code_hash = data.archive_file.rotation_lambda[0].output_base64sha256
  timeout          = 30
  tags             = var.tags
}

resource "aws_lambda_permission" "allow_secrets_manager" {
  count         = var.enable_secret_rotation ? 1 : 0
  statement_id  = "AllowExecutionFromSecretsManager"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.rotation[0].function_name
  principal     = "secretsmanager.amazonaws.com"
}

resource "aws_secretsmanager_secret_rotation" "db_credentials" {
  count               = var.enable_secret_rotation ? 1 : 0
  secret_id           = aws_secretsmanager_secret.db_credentials.id
  rotation_lambda_arn = aws_lambda_function.rotation[0].arn

  rotation_rules {
    automatically_after_days = var.rotation_days
  }

  depends_on = [
    aws_secretsmanager_secret_version.db_credentials,
    aws_lambda_permission.allow_secrets_manager
  ]
}
