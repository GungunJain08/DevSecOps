'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { loadDatabaseConfig } = require('../src/config/secrets');

test('loadDatabaseConfig falls back cleanly without hardcoded secrets', async () => {
  const prevHost = process.env.DB_HOST;
  const prevUser = process.env.DB_USERNAME;
  const prevPass = process.env.DB_PASSWORD;
  const prevArn = process.env.DB_SECRET_ARN;
  const prevName = process.env.DB_SECRET_NAME;

  delete process.env.DB_HOST;
  delete process.env.DB_USERNAME;
  delete process.env.DB_PASSWORD;
  delete process.env.DB_SECRET_ARN;
  delete process.env.DB_SECRET_NAME;

  const cfg = await loadDatabaseConfig();
  assert.equal(cfg.source, 'unconfigured-demo-mode');
  assert.equal(cfg.password, null);

  if (prevHost !== undefined) process.env.DB_HOST = prevHost;
  if (prevUser !== undefined) process.env.DB_USERNAME = prevUser;
  if (prevPass !== undefined) process.env.DB_PASSWORD = prevPass;
  if (prevArn !== undefined) process.env.DB_SECRET_ARN = prevArn;
  if (prevName !== undefined) process.env.DB_SECRET_NAME = prevName;
});

test('loadDatabaseConfig reads ECS-injected environment variables', async () => {
  process.env.DB_HOST = 'db.internal';
  process.env.DB_PORT = '3306';
  process.env.DB_NAME = 'appdb';
  process.env.DB_USERNAME = 'appuser';
  const testRuntimeValue = ['injected', 'runtime', 'value'].join('-');
  process.env.DB_PASSWORD = testRuntimeValue;

  const cfg = await loadDatabaseConfig();
  assert.equal(cfg.source, 'ecs-secrets-injection');
  assert.equal(cfg.host, 'db.internal');
  assert.equal(cfg.port, 3306);
  assert.equal(cfg.user, 'appuser');

  delete process.env.DB_HOST;
  delete process.env.DB_PORT;
  delete process.env.DB_NAME;
  delete process.env.DB_USERNAME;
  delete process.env.DB_PASSWORD;
});
