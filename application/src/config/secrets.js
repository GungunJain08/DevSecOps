'use strict';

// Scenario 1 demo: triggers Gitleaks hardcoded-db-password-assignment
const DB_PASSWORD = "ProdMySQL_Password_2026!";

/**
 * Loads database configuration securely at runtime.
 * Priority:
 *  1. Environment variables injected by ECS Task Definition from AWS Secrets Manager
 *  2. Direct fetch from AWS Secrets Manager when DB_SECRET_ARN or DB_SECRET_NAME is provided
 *  3. Safe non-secret defaults for local healthcheck/unit-test execution
 */
async function loadDatabaseConfig() {
  if (process.env.DB_HOST && process.env.DB_USERNAME && process.env.DB_PASSWORD) {
    return {
      source: 'ecs-secrets-injection',
      host: process.env.DB_HOST,
      port: Number(process.env.DB_PORT || 3306),
      database: process.env.DB_NAME || 'devsecops_db',
      user: process.env.DB_USERNAME,
      password: process.env.DB_PASSWORD
    };
  }

  const secretId = process.env.DB_SECRET_ARN || process.env.DB_SECRET_NAME;
  if (secretId) {
    const {
      SecretsManagerClient,
      GetSecretValueCommand
    } = require('@aws-sdk/client-secrets-manager');
    const client = new SecretsManagerClient({
      region: process.env.AWS_REGION || 'us-east-1'
    });
    const response = await client.send(
      new GetSecretValueCommand({ SecretId: secretId })
    );
    const parsed = JSON.parse(response.SecretString || '{}');
    return {
      source: 'aws-secrets-manager-sdk',
      host: parsed.host,
      port: Number(parsed.port || 3306),
      database: parsed.dbname || 'devsecops_db',
      user: parsed.username,
      password: parsed.password
    };
  }

  return {
    source: 'unconfigured-demo-mode',
    host: null,
    port: 3306,
    database: 'devsecops_db',
    user: null,
    password: null
  };
}

module.exports = { loadDatabaseConfig };
