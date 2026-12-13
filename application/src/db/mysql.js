'use strict';

const mysql = require('mysql2/promise');
const { loadDatabaseConfig } = require('../config/secrets');

let pool = null;
let configSource = 'uninitialized';

async function getDbPool() {
  if (pool) {
    return { pool, configSource };
  }

  const cfg = await loadDatabaseConfig();
  configSource = cfg.source;

  if (!cfg.host || !cfg.user || !cfg.password) {
    return { pool: null, configSource };
  }

  pool = mysql.createPool({
    host: cfg.host,
    port: cfg.port,
    database: cfg.database,
    user: cfg.user,
    password: cfg.password,
    waitForConnections: true,
    connectionLimit: 5,
    queueLimit: 0,
    ssl: process.env.DB_SSL === 'true' ? { rejectUnauthorized: true } : undefined
  });

  return { pool, configSource };
}

async function checkDatabaseHealth() {
  try {
    const { pool: activePool, configSource: source } = await getDbPool();
    if (!activePool) {
      return {
        connected: false,
        mode: source,
        message: 'Database credentials not attached; running in stateless demo mode'
      };
    }
    await activePool.query('SELECT 1 AS ok');
    return {
      connected: true,
      mode: source,
      message: 'MySQL connection verified via Secrets Manager credentials'
    };
  } catch (err) {
    return {
      connected: false,
      mode: configSource,
      message: err.message
    };
  }
}

module.exports = { getDbPool, checkDatabaseHealth };
