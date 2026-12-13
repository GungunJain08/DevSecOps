'use strict';

const express = require('express');
const helmet = require('helmet');
const { checkDatabaseHealth } = require('./db/mysql');

function createApp() {
  const app = express();

  app.disable('x-powered-by');
  app.use(helmet());
  app.use(express.json({ limit: '100kb' }));

  app.get('/health', async (_req, res) => {
    const db = await checkDatabaseHealth();
    res.status(200).json({
      status: 'healthy',
      service: 'uc08-devsecops-app',
      timestamp: new Date().toISOString(),
      database: {
        connected: db.connected,
        credentialSource: db.mode
      }
    });
  });

  app.get('/', (_req, res) => {
    res.status(200).json({
      application: 'UC08 Secure DevSecOps Pipeline Demo',
      version: process.env.APP_VERSION || '1.0.0',
      securityControls: [
        'Bandit SAST',
        'npm audit SCA',
        'Gitleaks Secret Scan',
        'Trivy Container Scan',
        'Amazon Inspector Gate',
        'AWS Secrets Manager + KMS'
      ]
    });
  });

  app.get('/api/status', async (_req, res) => {
    const db = await checkDatabaseHealth();
    res.status(200).json({
      environment: process.env.NODE_ENV || 'production',
      database: db
    });
  });

  return app;
}

module.exports = { createApp };
